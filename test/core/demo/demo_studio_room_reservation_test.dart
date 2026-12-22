// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms of Studio Brighton in the Demo: what the studio starts with; and Emil, on his phone, reserves the Treatment
// room for his own clients, which Ada then sees in the planner at her desk, where a class dragged over it is refused.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_room_reservations.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/sessions/data/in_memory_session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/demo_studio.dart';

const RoomCaller _ada = (manages: true, reserves: false, practitionerId: null);
const RoomCaller _emil = (manages: false, reserves: true, practitionerId: 'demo-studio-emil');
const RoomCaller _reader = (manages: false, reserves: false, practitionerId: null);

DateTime _wall(DateTime at) => tz.TZDateTime.from(at, workspaceLocationOf(demoStudioZone));

InMemorySessionRoomReservations _rooms(RoomCaller caller, [RoomReservationStore? store]) =>
    demoRoomReservations(caller: (_) => caller, now: () => demoSeedNow, wall: _wall, store: store);

Future<List<RoomHold>> _holds(SessionRoomReservationPort rooms, {String workspaceId = demoStudioSpaceId}) =>
    rooms.holds(workspaceId, from: demoSeedNow, to: demoSeedNow.add(const Duration(days: 28)));

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The studio as Emil opens it: he is the member his practitioner is.
FakeWorkspaceRepository _emilsStudio() {
  final studio = FakeWorkspaceRepository(workspaces: [demoStudioSpace()]);
  seedStudioPeople(studio);
  return studio
    ..serverDefaultWorkspaceId = demoStudioSpaceId
    ..myMember = studio.otherMembers.singleWhere((m) => m.id == demoStudioEmilMemberId);
}

void main() {
  test('the studio starts with Emil on Saturday, a workshop of Dalia and a cleaning; the other businesses with nothing', () async {
    String read(RoomHold h) {
      final d = h.details!;
      final from = _wall(d.startsAt), until = _wall(d.endsAt);
      return '${h.room} ${d.purpose!.wire} ${d.practitioner} ${from.weekday} ${from.hour}-${until.hour}';
    }

    final rooms = _rooms(_ada);
    expect((await _holds(rooms)).map(read), unorderedEquals([
      'Treatment room own_work Emil Brandt ${DateTime.saturday} 9-12',
      'Studio A business Dalia Okafor ${DateTime.saturday} 14-17',
      'Studio A not_bookable  ${DateTime.monday} 8-10',
    ]));
    expect(await _holds(rooms, workspaceId: demoFirstSpaceId), isEmpty);
    expect((await _holds(_rooms(_reader))).map((h) => h.details), everyElement(isNull),
        reason: 'whoever only sees the rooms is told neither for whom nor what for');
    expect(demoPractitionerOf(demoStudioSpaceId, demoStudioEmilMemberId), 'demo-studio-emil');
  });

  testWidgets('Emil reserves on the phone; Ada sees it in the planner and cannot place a class over it', (tester) async {
    // Ada opens the studio, the way a visitor picks its example
    _size(tester, const Size(1440, 1000));
    final outer = await enterDemoStudio(tester);
    final ada = await pumpDemoStudio(tester, outer);
    expect(ada.read(currentWorkspaceProvider).value?.id, demoStudioSpaceId);
    final kept = (ada.read(sessionRoomReservationPortProvider) as InMemorySessionRoomReservations).store;

    // Emil, on his phone, asks the same studio
    _size(tester, const Size(390, 844));
    final emil = _rooms(_emil, kept);
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...standardTestOverrides(
          workspace: _emilsStudio(),
          sessionRoomReservations: emil,
        ),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue({WorkspacePermission.viewRoster, WorkspacePermission.reserveRooms}),
      ],
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionRoster));
    await tester.pumpAndSettle();
    await _tap(tester, _key('roster-next-day'));
    await _tap(tester, _key('room-reserve-open'));
    await _tap(tester, _key('room-reserve-purpose-own_work'));
    expect(find.descendant(of: _key('room-reserve-room-$demoStudioARoomId'), matching: find.textContaining('own')), findsOneWidget,
        reason: 'Studio A is not open to a practitioner\'s own work, and says so');
    await _tap(tester, _key('room-reserve-room-$demoTreatmentRoomId'));
    await _tap(tester, _key('room-reserve-submit'));
    expect(find.descendant(of: _key('room-holds'), matching: find.textContaining('Treatment room')), findsOneWidget);
    final mine = (await _holds(emil)).where((h) => h.mine && h.details!.reservationId.startsWith('room-reservation-')).single;

    // Ada, at her desk, on that Thursday
    _size(tester, const Size(1440, 1000));
    final day = _wall(mine.heldFrom);
    expect(day.weekday, DateTime.thursday);
    final desk = await pumpDemoStudio(tester, outer,
        location: '/calendar?board=sessions&view=day&day=${day.toIso8601String().substring(0, 10)}');
    final hold = _key('planner-hold-${mine.key}');
    expect(hold, findsOneWidget);
    expect(find.descendant(of: hold, matching: find.textContaining('Emil Brandt')), findsOneWidget);

    final mat = find.byWidgetPredicate((w) => '${w.key}'.contains('planner-session-demo-studio-'));
    expect(mat, findsOneWidget, reason: 'the mat class of Thursday noon, in Studio A');
    await tester.drag(mat, tester.getTopLeft(hold) - tester.getTopLeft(mat));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppLocalizationsEn().refusalSessionRoomReserved), findsOneWidget);
    expect(await desk.read(sessionChangeSetPortProvider).draft(demoStudioSpaceId), isNull,
        reason: 'the class stays where it was');
    expect(tester.takeException(), isNull);
  });
}
