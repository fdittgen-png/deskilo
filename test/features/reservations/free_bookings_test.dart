// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: whoever may cancel the bookings of others frees those of somebody who left, all that can be, and only after a question
// that says how many and until when; who may not is offered nothing.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/features/reservations/application/free_bookings.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/reservations/presentation/widgets/free_bookings_button.dart';
import 'package:deskilo/features/reservations/providers/free_bookings_provider.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _now = DateTime.utc(2027, 1, 2, 10);

/// The bookings of a business; [refused] are those the server does not cancel.
class _Bookings extends Fake implements ReservationRepository {
  _Bookings({this.refused = const {}});

  final Set<String> refused;
  final cancelled = <String>[];
  int reads = 0;

  Reservation _booking(String id, int day, {String member = 'left', ReservationStatus status = ReservationStatus.reserved}) => Reservation(
    id: id,
    workspaceId: 'ws',
    seatId: 's',
    memberId: member,
    startsAt: _now.add(Duration(days: day)),
    endsAt: _now.add(Duration(days: day, hours: 2)),
    status: cancelled.contains(id) ? ReservationStatus.cancelled : status,
  );

  @override
  Future<List<Reservation>> fetchWindow(String workspaceId, {required DateTime from, required DateTime to}) async {
    reads++;
    return [
      _booking('last', 400),
      _booking('first', 1),
      _booking('past', -1),
      _booking('gone', 2, status: ReservationStatus.cancelled),
      _booking('other', 3, member: 'here'),
    ];
  }

  @override
  Future<void> cancel(String reservationId) async {
    if (refused.contains(reservationId)) throw StateError('not cancellable');
    cancelled.add(reservationId);
  }
}

/// Shows the action for the bookings of [repository].
Future<void> _pump(WidgetTester tester, _Bookings repository) async {
  await pumpApp(
    tester,
    const Scaffold(body: FreeBookingsButton(memberId: 'left', name: 'Ann')),
    overrides: [
      ...demoOverrides(DemoFixture.build()),
      freeBookingsProvider.overrideWithValue(FreeBookings(repository)),
      comingBookingsOfProvider.overrideWith((ref, id) => FreeBookings(repository).comingOf('ws', id, _now)),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  const open = ValueKey('member-left-free-left');

  test('the coming bookings of the person are found, the earliest first', () async {
    final coming = await FreeBookings(_Bookings()).comingOf('ws', 'left', _now);
    expect([for (final r in coming) r.id], ['first', 'last']);
  });

  testWidgets('the question says how many and until when, and the bookings are freed', (tester) async {
    final repository = _Bookings();
    await _pump(tester, repository);
    expect(find.text('Free 2 bookings'), findsOneWidget);
    await tester.tap(find.byKey(open));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ann still has 2 bookings ahead, the last one on'), findsOneWidget);
    expect(find.byType(FreeBookingsQuestion), findsOneWidget);
    expect(find.textContaining('2028'), findsOneWidget);
    expect(repository.cancelled, isEmpty);
    await tester.tap(find.byKey(const ValueKey('member-left-free-confirm')));
    await tester.pumpAndSettle();
    expect(repository.cancelled, ['first', 'last']);
    expect(find.text('2 bookings were freed.'), findsOneWidget);
    expect(find.byKey(open), findsNothing);
  });

  testWidgets('whoever says no frees nothing', (tester) async {
    final repository = _Bookings();
    await _pump(tester, repository);
    await tester.tap(find.byKey(open));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('member-left-free-cancel')));
    await tester.pumpAndSettle();
    expect(repository.cancelled, isEmpty);
    expect(find.byKey(open), findsOneWidget);
  });

  testWidgets('a booking that is refused is counted, the others are freed, and it can be tried again', (tester) async {
    final repository = _Bookings(refused: {'first'});
    await _pump(tester, repository);
    await tester.tap(find.byKey(open));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('member-left-free-confirm')));
    await tester.pumpAndSettle();
    expect(repository.cancelled, ['last']);
    expect(find.text('1 booking was freed. 1 booking was not and can be opened in the calendar.'), findsOneWidget);
    expect(find.text('Free 1 booking'), findsOneWidget);
  });

  test('who may not cancel the bookings of others is offered none, and nothing is read', () async {
    final repository = _Bookings();
    final container = ProviderContainer(overrides: [
      freeBookingsProvider.overrideWithValue(FreeBookings(repository)),
      actsForReservationsProvider.overrideWithValue(false),
    ]);
    addTearDown(container.dispose);
    expect(await container.read(comingBookingsOfProvider('left').future), isEmpty);
    expect(repository.reads, 0);
  });
}
