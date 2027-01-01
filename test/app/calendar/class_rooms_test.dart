// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms held, on the calendar of classes of the Demo's studio: Dalia's workshop stands in Studio A's row, opened by the
// keyboard, and a class is planned inside it with its room, day, hour and teacher filled in, in the draft until it is
// published. On a phone what is held stands among the hours of the day. Copying last week leaves out a class whose room is
// held then.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioYogaFlowId;
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/board_finders.dart';
import '../../helpers/screens/demo_studio.dart';
import '../../helpers/screens/desk_calendar.dart' show demoToday, goTo, pumpDeskCalendar;

final _saturday = demoStudioMovedSaturday(demoDateOf(demoSeedNow));

String _iso(DateTime day) => day.toIso8601String().substring(0, 10);

/// The day of [day] on the calendar of classes; [byRoom] with a row for each room.
String _dayOf(DateTime day, {bool byRoom = false}) =>
    '/calendar?board=sessions&view=day&day=${_iso(day)}${byRoom ? '&mode=resources' : ''}';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The hold of [reservation] in the studio, as Ada reads it.
Future<RoomHold> _hold(ProviderContainer demo, String reservation) async =>
    (await demo
            .read(sessionRoomReservationPortProvider)
            .holds(demoStudioSpaceId, from: demoSeedNow, to: demoSeedNow.add(const Duration(days: 14))))
        .singleWhere((hold) => hold.details!.reservationId == 'demo-room-reservation-$reservation');

void main() {
  testWidgets('a class is planned inside the workshop from the keyboard, and only Publish gives it', (tester) async {
    _size(tester, const Size(1440, 1000));
    final demo = await pumpDemoStudio(tester, await enterDemoStudio(tester), location: _dayOf(_saturday, byRoom: true));
    final held = boardItem('hold-${(await _hold(demo, 'dalia')).key}');
    expect(held, findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Dalia Okafor')), findsWidgets);

    // the board is one Tab stop: inside it the arrows go down the room, and Enter opens what the keyboard stands on
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    for (var i = 0; i < 40 && FocusManager.instance.primaryFocus?.debugLabel != 'board'; i++) {
      await press(LogicalKeyboardKey.tab);
    }
    for (var i = 0; i < 8; i++) {
      await press(LogicalKeyboardKey.enter);
      if (_key('room-hold-plan').evaluate().isNotEmpty) break;
      await press(LogicalKeyboardKey.escape);
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(_key('room-hold-sheet'), findsOneWidget);
    await _tap(tester, _key('room-hold-plan'));

    // the room, the day, the hour and the teacher stand already; what is given is chosen
    await _tap(tester, _key('session-timetable-service-$demoStudioYogaFlowId'));
    await _tap(tester, _key('planner-entry-add'));
    final draft = await demo.read(sessionChangeSetPortProvider).draft(demoStudioSpaceId);
    final entry = (draft!.changes.single as EntryPlanned).entry;
    expect(
      (entry.serviceId, entry.roomId, entry.practitionerId, entry.startMinute),
      (demoStudioYogaFlowId, demoStudioARoomId, 'demo-studio-dalia', 14 * 60),
    );
    expect((entry.validFrom, entry.validUntil), (_saturday, _saturday), reason: 'one class, not a weekly one');
    Future<int> given() async =>
        (await demo.read(sessionTimetableRepositoryProvider).entries(demoStudioSpaceId)).length;
    final before = await given();
    await _tap(tester, find.byKey(const ValueKey('planner-publish')));
    expect(await given(), before + 1, reason: 'nothing was given before Publish');
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone the rooms held stand among the hours of the day, and open', (tester) async {
    _size(tester, const Size(390, 844));
    final demo = await pumpDemoStudio(tester, await enterDemoStudio(tester), location: _dayOf(_saturday));
    expect(boardItem('hold-${(await _hold(demo, 'dalia')).key}'), findsOneWidget);
    final his = boardItem('hold-${(await _hold(demo, 'emil')).key}');
    await _tap(tester, his);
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
    await demo
        .read(sessionRoomReservationPortProvider)
        .reserve(
          'ws-1',
          requestId: 'block',
          request: RoomReserveRequest(
            roomId: 'demo-class-room-studio',
            purpose: RoomPurpose.notBookable,
            startsAt: tz.TZDateTime(zone, tuesday.year, tuesday.month, tuesday.day, 11),
            endsAt: tz.TZDateTime(zone, tuesday.year, tuesday.month, tuesday.day, 12),
          ),
        );
    await goTo(tester, '/calendar?board=sessions&view=week&day=${_iso(tuesday)}');
    await pressBoardTool(tester, 'copy-week');
    expect(find.textContaining('1 class was not copied'), findsOneWidget);
    final draft = await demo.read(sessionChangeSetPortProvider).draft('ws-1');
    expect(
      [
        for (final change in draft?.changes ?? const <PlanChange>[])
          if (change is EntryPlanned) change.entry.validFrom,
      ],
      isNot(contains(tuesday)),
      reason: 'the other classes of last week are copied',
    );
  });
}
