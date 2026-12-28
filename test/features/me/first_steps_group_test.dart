// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp group beside the first steps of a new member: offered while a step is open, gone after "I am in", and never in the way of
// the steps when it cannot be read.
import 'package:deskilo/core/demo/data/profile_repository.dart';
import 'package:deskilo/core/privacy/privacy_policy.dart';
import 'package:deskilo/features/me/domain/getting_started.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/providers/whatsapp_group_providers.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/no_my_sessions.dart';
import '../../helpers/whatsapp_groups.dart';
import 'me_app.dart';

/// A place where one booking was made, so that only the name and photo can still be open.
class _OneBooking implements MyReservationsRepository {
  @override
  Future<MyReservationsLimits> limits() async =>
      const MyReservationsLimits(windowDays: 7, maxDays: 60, concurrency: 4, timeout: Duration(seconds: 12));

  @override
  Future<MyReservationsPage> page(MyReservationsSource source, MyReservationsQuery query) async {
    final start = DateTime(kTestNow.year, kTestNow.month, kTestNow.day + 1, 9);
    return MyReservationsPage(
      source: source.installationId,
      items: [
        MyReservationItem(
          id: 'b1',
          workspaceId: 'ws-1',
          workspaceName: 'Harbour',
          placeKind: MyReservationPlaceKind.desk,
          placeId: 'd1',
          placeLabel: 'Desk 1',
          startsAt: start,
          endsAt: start.add(const Duration(hours: 2)),
          status: ReservationStatus.reserved,
          checkedInAt: null,
          checkedOutAt: null,
        ),
      ],
      next: null,
      hasMore: false,
    );
  }
}

/// Groups that cannot be read.
class _Unreadable implements WhatsappGroupRepository {
  @override
  Future<List<MyWhatsappGroup>> mine(String workspaceId) => Future.error(Exception('no network'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Today of a member with [groups]; [complete] when all four steps are done.
Future<GoRouter> _today(
  WidgetTester tester,
  WhatsappGroupRepository groups, {
  bool complete = false,
  Size size = const Size(420, 2400),
}) async {
  final router = await pumpMeApp(
    tester,
    workspace: twoSpaces(),
    profile: FakeProfileRepository(
      profiles: [
        Profile(
          id: 'user-1',
          displayName: 'Ada Lovelace',
          avatarPath: complete ? 'user-1/avatar' : null,
          privacyAcceptedVersion: kPrivacyPolicyVersion,
          privacyAcceptedAt: DateTime.utc(2026, 8, 30),
        ),
      ],
    ),
    size: size,
    extraOverrides: [
      personalShellEnabledProvider.overrideWithValue(true),
      noMySessions,
      whatsappGroupRepositoryProvider.overrideWithValue(groups),
      myReservationsRepositoryProvider.overrideWithValue(_OneBooking()),
      myReservationsSourcesProvider.overrideWith(
        (ref) async => const [
          MyReservationsSource(installationId: 'inst-a', workspaceIds: ['ws-1'], hostedHere: true, labels: ['Harbour']),
        ],
      ),
    ],
  );
  await goTo(tester, router, '/me');
  return router;
}

final _group = find.byKey(const ValueKey('me-first-steps-group'));
const _left = 'One step left · Add your name and photo';

void main() {
  testWidgets('the first group one is not in stands below the open step and leads to its page', (tester) async {
    final router = await _today(tester, groupsFor('student'));
    expect(find.text(_left), findsOneWidget);
    expect(find.descendant(of: _group, matching: find.text('Everyone')), findsOneWidget);
    await tester.tap(_group);
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), '/whatsapp-group/ws-1/all');
  });

  testWidgets('it is gone once the person said that they are in a group', (tester) async {
    final groups = groupsFor('student');
    await groups.markJoined('ws-1', 'yoga', requestId: 'r1', joined: true);
    await _today(tester, groups);
    expect(find.text(_left), findsOneWidget);
    expect(_group, findsNothing);
  });

  testWidgets('without a group, and with groups that cannot be read, the steps stand as they are', (tester) async {
    for (final groups in [groupsFor('student', groups: []), _Unreadable()]) {
      await _today(tester, groups);
      expect(find.text(_left), findsOneWidget);
      expect(_group, findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('somebody who did all steps sees nothing come back because of a group', (tester) async {
    await _today(tester, groupsFor('student'), complete: true);
    expect(find.byKey(const ValueKey('me-first-steps-row')), findsNothing);
    expect(_group, findsNothing);
  });

  test('a group stands only beside a step that is known to be open', () {
    expect(groupMayStand({StartedStep.space: true, StartedStep.profile: false}), isTrue);
    expect(groupMayStand({StartedStep.space: true, StartedStep.profile: null}), isFalse);
    expect(groupMayStand({for (final step in StartedStep.values) step: true}), isFalse);
  });

  testWidgets('it fits in German on a phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    tester.platformDispatcher.localeTestValue = const Locale('de');
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _today(tester, groupsFor('student'), size: const Size(390, 4000));
    expect(find.descendant(of: _group, matching: find.text('Der WhatsApp-Gruppe beitreten')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
