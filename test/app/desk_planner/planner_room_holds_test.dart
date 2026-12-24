// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms held, in the planner of the Demo's studio: Dalia's workshop stands in Studio A's column, opened by the
// keyboard, and a class is planned inside it with its room, day, hour and teacher filled in -- in the draft until it is
// published. On a phone the holds stand above the day's classes. Copy last week leaves out a class whose room is held then.
// A failed read of the holds is said above the grid, with Try again.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/desk_planner/desk_planner_draft.dart';
import 'package:deskilo/app/desk_planner/desk_planner_page.dart';
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioYogaFlowId;
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/providers/session_plan_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/demo_studio.dart';
import '../../helpers/screens/desk_calendar.dart' show demoToday, goTo, pumpDeskCalendar;

final _saturday = demoStudioMovedSaturday(demoDateOf(demoSeedNow));

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

String _planner(DateTime day) => '/calendar?board=sessions&view=day&day=${_iso(day)}';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The hold of [reservation] in the studio, as Ada reads it.
Future<RoomHold> _hold(ProviderContainer demo, String reservation) async => (await demo
        .read(sessionRoomReservationPortProvider)
        .holds(demoStudioSpaceId, from: demoSeedNow, to: demoSeedNow.add(const Duration(days: 14))))
    .singleWhere((h) => h.details!.reservationId == 'demo-room-reservation-$reservation');

/// Holds that cannot be read until [fails] is false.
class _NoAnswer implements SessionRoomReservationPort {
  bool fails = true;

  @override
  Future<List<RoomHold>> holds(String workspaceId, {required DateTime from, required DateTime to}) async =>
      fails ? throw TimeoutException('no answer') : const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// A week with no class in it.
class _NoClasses implements SessionPlanReader {
  const _NoClasses();

  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async =>
      const [];
}

void main() {
  testWidgets('a class is planned inside the workshop from the keyboard, and only Publish gives it', (tester) async {
    _size(tester, const Size(1440, 1000));
    final demo = await pumpDemoStudio(tester, await enterDemoStudio(tester), location: _planner(_saturday));
    final semantics = tester.ensureSemantics();
    final dalia = await _hold(demo, 'dalia');
    final block = _key('planner-hold-${dalia.key}');
    expect(block, findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Studio A.*Dalia Okafor', dotAll: true)), findsWidgets);
    semantics.dispose();

    Focus.of(tester.element(find.descendant(of: block, matching: find.byType(Text)).first)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_key('room-hold-sheet'), findsOneWidget);
    await _tap(tester, _key('room-hold-plan'));

    // the room, the day, the hour and the teacher stand already; what is given is chosen
    await _tap(tester, _key('session-timetable-service-$demoStudioYogaFlowId'));
    await _tap(tester, _key('planner-entry-add'));
    final draft = await demo.read(sessionChangeSetPortProvider).draft(demoStudioSpaceId);
    final entry = (draft!.changes.single as EntryPlanned).entry;
    expect((entry.serviceId, entry.roomId, entry.practitionerId, entry.startMinute),
        (demoStudioYogaFlowId, demoStudioARoomId, 'demo-studio-dalia', 14 * 60));
    expect((entry.validFrom, entry.validUntil), (_saturday, _saturday), reason: 'one class, not a weekly one');
    Future<int> given() async => (await demo.read(sessionTimetableRepositoryProvider).entries(demoStudioSpaceId)).length;
    final before = await given();
    await _tap(tester, find.byKey(deskPlannerPublishKey));
    expect(await given(), before + 1, reason: 'nothing was given before Publish');
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone the rooms held stand above the classes of the day, and open', (tester) async {
    _size(tester, const Size(390, 844));
    await pumpDemoStudio(tester, await enterDemoStudio(tester), location: _planner(_saturday));
    expect(_key('room-reserve-open'), findsOneWidget);
    expect(find.descendant(of: _key('room-holds'), matching: find.byType(ListTile)), findsNWidgets(2));
    await _tap(tester, find.textContaining('Emil Brandt'));
    expect(_key('room-hold-sheet'), findsOneWidget);
    expect(_key('room-hold-plan'), findsNothing, reason: 'his own clients: no class of the studio');
    expect(tester.takeException(), isNull);
  });

  testWidgets('copying last week leaves out the class whose room is held then, and says so', (tester) async {
    final today = DateTime.parse(demoToday());
    final tuesday = DateTime(today.year, today.month, today.day - today.weekday + DateTime.tuesday + 7);
    await pumpDeskCalendar(tester, size: const Size(1600, 1100));
    final demo = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    final zone = workspaceLocationOf(demo.read(currentWorkspaceProvider).value!.timezone);
    await demo.read(sessionRoomReservationPortProvider).reserve('ws-1', requestId: 'block', request: RoomReserveRequest(
      roomId: 'demo-room-studio',
      purpose: RoomPurpose.notBookable,
      startsAt: tz.TZDateTime(zone, tuesday.year, tuesday.month, tuesday.day, 11),
      endsAt: tz.TZDateTime(zone, tuesday.year, tuesday.month, tuesday.day, 12),
    ));
    await goTo(tester, '/calendar?board=sessions&day=${_iso(tuesday)}');
    await _tap(tester, _key('planner-copy-week'));
    expect(find.textContaining('1 class was not copied'), findsOneWidget);
    final draft = await demo.read(sessionChangeSetPortProvider).draft('ws-1');
    expect(
      draft!.changes.cast<EntryPlanned>().map((c) => c.entry.copiedFrom!.entryId),
      allOf(isNotEmpty, isNot(contains('demo-timetable-yoga-tuesday-extra'))),
      reason: 'the other classes of one date come, the one whose room is held does not',
    );
  });

  testWidgets('holds that cannot be read are said above the grid, with Try again', (tester) async {
    _size(tester, const Size(1440, 1000));
    final rooms = _NoAnswer();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...standardTestOverrides(
          sessionRoomReservations: rooms,
          sessionResources: InMemorySessionResources(offered: (_, _) async => true, rooms: const {
            'ws-1': [SessionRoom(id: 'a', name: 'Studio A', kind: 'Studio', capacity: 12)],
          }),
        ),
        sessionPlanReaderProvider.overrideWithValue(const _NoClasses()),
        // the floor plan's bookings and the draft answer: a failure of theirs is said on its own
        roomBookedSpansProvider.overrideWith((ref, _) async => const []),
        sessionPlanDraftProvider.overrideWith((ref, _) async => null),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      ],
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    await goTo(tester, '/calendar?board=sessions');
    expect(find.byType(DeskPlannerPage), findsOneWidget);
    expect(find.byType(ReadFailureBanner), findsOneWidget);
    expect(find.byKey(deskPlannerColumnsKey), findsOneWidget, reason: 'the week stands below it');
    rooms.fails = false;
    await _tap(tester, find.descendant(of: find.byType(ReadFailureBanner), matching: find.byType(TextButton)));
    expect(find.byType(ReadFailureBanner), findsNothing);
  });
}
