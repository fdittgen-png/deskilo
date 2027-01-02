// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The coming bookings on a person's page hold their classes and appointments beside the places, in order of time: the page
// says that nothing is coming only when there is none of all, says when they could not be read, and keeps what it showed
// before for a reader who may not read the business's classes.
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_desk_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A booking of the service [service], [hours] from now.
DeskCustomerBooking _booking(String service, int hours, {RosterPlaceState state = RosterPlaceState.booked, bool cancelled = false}) =>
    DeskCustomerBooking(
      id: 'b-$service',
      sessionId: 's-$service',
      startsAt: kTestNow.add(Duration(hours: hours)).toUtc(),
      service: service,
      state: state,
      cancelled: cancelled,
    );

/// The desk's read of a person's bookings, which fails as long as [down].
class _Desk implements DeskCustomersPort {
  _Desk(this.bookings);

  final List<DeskCustomerBooking> bookings;
  bool down = false;
  int reads = 0;

  @override
  Future<DeskCustomers> read(String workspaceId) => throw UnimplementedError('the page reads one person');

  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) async {
    reads++;
    if (down) throw StateError('no answer');
    return bookings;
  }
}

Future<void> _open(WidgetTester tester, _Desk desk, {List<Override> more = const []}) async {
  await pumpApp(
    tester,
    const MemberPage(memberId: 'member-1'),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      deskCustomersPortProvider.overrideWithValue(desk),
      ...more,
    ],
  );
  await tester.pumpAndSettle();
}

Finder _in(String text) =>
    find.descendant(of: find.byKey(const ValueKey('member-page-now')), matching: find.textContaining(text));

void main() {
  testWidgets('a class and an appointment stand among the coming bookings, the next one first', (tester) async {
    await _open(tester, _Desk([
      _booking('Yoga', 50),
      _booking('Osteopathy', 26),
      _booking('Past', -26),
      _booking('Given up', 30, state: RosterPlaceState.unknown, cancelled: true),
    ]));
    expect(find.text('No upcoming reservations'), findsNothing);
    expect(
      find.descendant(of: find.byKey(const ValueKey('member-page-now-line')), matching: find.textContaining('Osteopathy')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey('member-page-session-b-Yoga')), matching: find.textContaining('Yoga')),
      findsOneWidget,
    );
    expect(_in('Past'), findsNothing);
    expect(_in('Given up'), findsNothing);
  });

  testWidgets('no place, no class and no appointment: nothing is coming', (tester) async {
    await _open(tester, _Desk(const []));
    expect(find.text('No upcoming reservations'), findsOneWidget);
  });

  testWidgets('a read that failed is said, never "no upcoming", and is tried again', (tester) async {
    final desk = _Desk([_booking('Osteopathy', 26)])..down = true;
    await _open(tester, desk);
    expect(find.text('No upcoming reservations'), findsNothing);
    desk.down = false;
    final retry = find.descendant(of: find.byKey(const ValueKey('member-page-now')), matching: find.text('Try again'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(_in('Osteopathy'), findsOneWidget);
  });

  testWidgets('a reader without the services of the business sees what they saw, and nothing more is read', (tester) async {
    final desk = _Desk([_booking('Osteopathy', 26)]);
    await _open(tester, desk, more: [
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()..remove(WorkspacePermission.manageServices)),
      // somebody else's page, not one's own
      myMemberProvider.overrideWith((ref) async => null),
    ]);
    expect(desk.reads, 0);
    expect(_in('Osteopathy'), findsNothing);
    expect(find.text('No upcoming reservations'), findsOneWidget);
  });
}
