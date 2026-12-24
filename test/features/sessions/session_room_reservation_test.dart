// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A room reserved from the day page: a practitioner says what it is for (nothing is chosen beforehand), sees every room at
// that time, the ones not free greyed with the reason, and reserves one once, also when the button is hit twice, Enter is
// held or the answer is lost. Whoever may only see the rooms reads that one is taken, and when. The holder and a manager
// open it: move it, cancel it (refused with the number of people booked), plan a class inside it. A failed read is said
// with Try again. On a phone (390) and at the desk (1440).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/presentation/session_room_hold_sheet.dart';
import 'package:deskilo/features/sessions/presentation/session_room_reserve_fields.dart';
import 'package:deskilo/features/sessions/presentation/session_room_reserve_sheet.dart';
import 'package:deskilo/features/sessions/presentation/widgets/session_room_holds.dart';
import 'package:deskilo/features/sessions/providers/session_room_reservation_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

const _rooms = [
  SessionRoom(id: 'a', name: 'Studio A', kind: 'Studio', capacity: 12),
  SessionRoom(id: 't', name: 'Treatment room', kind: 'Treatment'),
];

const RoomCaller _emil = (manages: false, reserves: true, practitionerId: 'emil');
const RoomCaller _ada = (manages: true, reserves: false, practitionerId: null);
const RoomCaller _reader = (manages: false, reserves: false, practitionerId: null);

const _emilHolds = {WorkspacePermission.viewRoster, WorkspacePermission.reserveRooms};
const _adaHolds = {WorkspacePermission.viewRoster, WorkspacePermission.manageServices};

/// Tomorrow at [hour] on the business's clock.
DateTime _tomorrow(int hour) {
  final berlin = workspaceLocationOf('Europe/Berlin');
  final today = tz.TZDateTime.from(kTestNow, berlin);
  return tz.TZDateTime(berlin, today.year, today.month, today.day + 1, hour);
}

/// The store, with answers and reads that can be lost.
class _Rooms implements SessionRoomReservationPort {
  _Rooms(this.store);

  final InMemorySessionRoomReservations store;

  /// How many reservations reached the server, and under which request ids.
  final List<String> sent = [];
  bool loseAnswer = false, silent = false, readFails = false;

  /// Holds the next reservation until it is completed.
  Completer<void>? gate;

  @override
  Future<List<RoomHold>> holds(String ws, {required DateTime from, required DateTime to}) async {
    if (readFails) throw TimeoutException('no answer');
    return store.holds(ws, from: from, to: to);
  }

  @override
  Future<RoomReserveOptions> options(String ws) => store.options(ws);

  @override
  Future<List<RoomAvailability>> rooms(RoomCheck check) => store.rooms(check);

  @override
  Future<RoomReservationAnswer> reserve(String ws, {required String requestId, required RoomReserveRequest request}) async {
    sent.add(requestId);
    await gate?.future;
    final answer = await store.reserve(ws, requestId: requestId, request: request);
    if (loseAnswer) throw TimeoutException('no answer');
    return answer;
  }

  @override
  Future<RoomReservationAnswer> move(String ws,
          {required String requestId, required String reservationId, required String roomId, required DateTime startsAt,
          required DateTime endsAt}) =>
      store.move(ws, requestId: requestId, reservationId: reservationId, roomId: roomId, startsAt: startsAt, endsAt: endsAt);

  @override
  Future<RoomReservationAnswer> cancel(String ws, {required String requestId, required String reservationId}) =>
      store.cancel(ws, requestId: requestId, reservationId: reservationId);

  @override
  Future<RoomReservationAnswer?> outcome(String ws, String requestId) async {
    if (silent) throw TimeoutException('no answer');
    return store.outcome(ws, requestId);
  }
}

KeptRoomReservation _kept(
  String id,
  String room,
  RoomPurpose purpose, {
  int from = 9,
  int until = 12,
  RoomReservationState state = RoomReservationState.reserved,
}) => (
  workspaceId: 'ws-1',
  roomId: room,
  details: RoomHoldDetails(
    reservationId: id,
    state: state,
    purpose: purpose,
    startsAt: _tomorrow(from),
    endsAt: _tomorrow(until),
    practitionerId: purpose == RoomPurpose.notBookable ? null : 'emil',
    practitioner: purpose == RoomPurpose.notBookable ? '' : 'Emil Brandt',
    note: 'Bring the table',
  ),
);

_Rooms _store(
  RoomCaller caller, {
  List<KeptRoomReservation> kept = const [],
  List<RoomClass> classes = const [],
  RoomReserveRules rules = const RoomReserveRules(ownWork: true),
}) => _Rooms(InMemorySessionRoomReservations(
  rooms: (_) async => _rooms,
  practitioners: (_) async => {'emil': 'Emil Brandt', 'dalia': 'Dalia Okafor'},
  caller: (_) => caller,
  now: () => kTestNow,
  wall: (at) => tz.TZDateTime.from(at, workspaceLocationOf('Europe/Berlin')),
  rules: (_) => rules,
  classes: (_, _, _) async => classes,
  seed: (_) => kept,
));

/// The day page of tomorrow, for whoever holds [permissions].
Future<void> _pump(
  WidgetTester tester,
  _Rooms rooms, {
  required Size size,
  required Set<WorkspacePermission> permissions,
  PlanClassInRoom? plan,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(
        // who only reserves rooms may not open the plan, and its notice would lie over the answers read here
        opensOnPlan: false,
        sessionRoomReservations: rooms,
        sessionResources: InMemorySessionResources(offered: (_, _) async => true, practitioners: const {
          'ws-1': [
            SessionPractitioner(id: 'emil', displayName: 'Emil Brandt'),
            SessionPractitioner(id: 'dalia', displayName: 'Dalia Okafor'),
          ],
        }),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
      myPermissionsProvider.overrideWithValue(permissions),
      planClassInRoomProvider.overrideWithValue(plan),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionRoster));
  await tester.pumpAndSettle();
  await _tap(tester, _key('roster-next-day'));
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The sheet with [purpose] and the Treatment room chosen, at nine tomorrow.
Future<void> _fill(WidgetTester tester, {String purpose = 'own_work'}) async {
  await _tap(tester, _key('room-reserve-open'));
  await _tap(tester, _key('room-reserve-purpose-$purpose'));
  await _tap(tester, _key('room-reserve-room-t'));
}

void main() {
  for (final size in [_phone, _desk]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('a practitioner says what the room is for, sees why one is not free, and reserves the other', (tester) async {
        final rooms = _store(_emil, classes: [
          (roomId: 'a', startsAt: _tomorrow(8), endsAt: _tomorrow(11), appointment: false, people: 3),
        ]);
        await _pump(tester, rooms, size: size, permissions: _emilHolds);
        expect(_key('room-holds'), findsNothing);
        await _tap(tester, _key('room-reserve-open'));

        // nothing is chosen for them, and the rooms wait for the answer
        expect(_key('room-reserve-rooms-later'), findsOneWidget);
        expect(_key('room-reserve-purpose-not_bookable'), findsNothing, reason: 'a block is the manager\'s');
        expect(_key('room-reserve-practitioner'), findsNothing, reason: 'they reserve for themselves only');
        await _tap(tester, _key('room-reserve-submit'));
        expect(find.text('Choose what the room is for.'), findsOneWidget);
        expect(rooms.sent, isEmpty);

        await _tap(tester, _key('room-reserve-purpose-own_work'));
        expect(find.descendant(of: _key('room-reserve-room-a'), matching: find.textContaining('08:00')), findsOneWidget,
            reason: 'a class takes Studio A, and until when is said');
        await _tap(tester, _key('room-reserve-room-a'));
        await _tap(tester, _key('room-reserve-submit'));
        expect(rooms.sent, isEmpty, reason: 'a room that is not free cannot be chosen');

        await _tap(tester, _key('room-reserve-room-t'));
        await _tap(tester, _key('room-reserve-submit'));
        expect(rooms.sent, hasLength(1));
        expect(_key('room-reserve-submit'), findsNothing);
        expect(find.textContaining('The room is reserved'), findsOneWidget);
        expect(find.descendant(of: _key('room-holds'), matching: find.textContaining('Treatment room')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('who may only see the rooms reads that one is taken and when, not by whom or what for', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pump(tester, _store(_reader, kept: [_kept('r', 't', RoomPurpose.ownWork)]),
            size: size, permissions: {WorkspacePermission.viewRoster});
        expect(_key('room-reserve-open'), findsNothing);
        final holds = _key('room-holds');
        expect(find.descendant(of: holds, matching: find.text('Treatment room · Taken')), findsOneWidget);
        expect(find.descendant(of: holds, matching: find.textContaining('9:00')), findsOneWidget);
        expect(find.textContaining('Emil Brandt'), findsNothing);
        expect(find.textContaining('own clients'), findsNothing);
        expect(find.textContaining('Bring the table'), findsNothing);
        await _tap(tester, find.text('Treatment room · Taken'));
        expect(_key('room-hold-sheet'), findsNothing, reason: 'there is nothing more to read');
        semantics.dispose();
      });

      testWidgets('a manager moves a request, and reads that somebody else decides', (tester) async {
        final rooms = _store(_ada, kept: [_kept('r', 't', RoomPurpose.ownWork, state: RoomReservationState.requested)]);
        await _pump(tester, rooms, size: size, permissions: _adaHolds);
        await _tap(tester, find.textContaining('Emil Brandt'));
        expect(_key('room-hold-sheet'), findsOneWidget);
        expect(find.text('Bring the table'), findsOneWidget);
        await _tap(tester, _key('room-hold-move'));
        expect(find.textContaining('somebody else than you decides'), findsOneWidget);
        await _tap(tester, _key('room-reserve-room-a'));
        await _tap(tester, _key('room-reserve-submit'));
        expect(find.textContaining('Somebody else now decides'), findsOneWidget);
        expect(find.descendant(of: _key('room-holds'), matching: find.textContaining('Studio A')), findsOneWidget);
      });

      testWidgets('a cancelling refused names how many are booked; without anybody it is asked, then done', (tester) async {
        final classes = [
          (roomId: 't', startsAt: _tomorrow(9), endsAt: _tomorrow(10), appointment: true, people: 2),
        ];
        final rooms = _store(_emil,
            kept: [_kept('r', 't', RoomPurpose.business)], classes: classes, rules: const RoomReserveRules(cancelHours: 0));
        await _pump(tester, rooms, size: size, permissions: _emilHolds);
        Future<void> cancel() async {
          await _tap(tester, find.textContaining('Treatment room').first);
          await _tap(tester, _key('room-hold-cancel'));
          expect(_key('room-hold-cancel-ask'), findsOneWidget);
        }

        await cancel();
        await _tap(tester, _key('room-hold-cancel-confirm'));
        expect(find.textContaining('2 people are booked'), findsOneWidget);
        expect(_key('room-holds'), findsOneWidget);

        classes.clear();
        await cancel();
        await _tap(tester, _key('room-hold-keep'));
        expect(_key('room-holds'), findsOneWidget);
        await cancel();
        await _tap(tester, _key('room-hold-cancel-confirm'));
        expect(_key('room-holds'), findsNothing);
      });

      testWidgets('a failed read is said, with Try again', (tester) async {
        final rooms = _store(_emil, kept: [_kept('r', 't', RoomPurpose.ownWork)])..readFails = true;
        await _pump(tester, rooms, size: size, permissions: _emilHolds);
        expect(_key('room-holds'), findsNothing);
        rooms.readFails = false;
        await _tap(tester, _key('room-holds-retry').first);
        expect(_key('room-holds'), findsOneWidget);
      });
    });
  }

  testWidgets('two taps and Enter held make one request', (tester) async {
    final rooms = _store(_emil)..gate = Completer();
    await _pump(tester, rooms, size: _phone, permissions: _emilHolds);
    await _fill(tester);
    await tester.tap(_key('room-reserve-submit'));
    await tester.tap(_key('room-reserve-submit'), warnIfMissed: false);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    rooms.gate!.complete();
    await tester.pumpAndSettle();
    expect(rooms.sent, hasLength(1));
    expect(await rooms.store.holds('ws-1', from: _tomorrow(0), to: _tomorrow(23)), hasLength(1));
  });

  testWidgets('a lost answer is asked about: the reservation made is said, and nothing is sent again', (tester) async {
    final rooms = _store(_emil)..loseAnswer = true;
    await _pump(tester, rooms, size: _phone, permissions: _emilHolds);
    await _fill(tester);
    await _tap(tester, _key('room-reserve-submit'));
    expect(rooms.sent, hasLength(1));
    expect(find.textContaining('The room is reserved'), findsOneWidget);
  });

  testWidgets('no word at all: the same confirmation again uses the same request, and one reservation stands', (tester) async {
    final rooms = _store(_emil)
      ..loseAnswer = true
      ..silent = true;
    await _pump(tester, rooms, size: _phone, permissions: _emilHolds);
    await _fill(tester);
    await _tap(tester, _key('room-reserve-submit'));
    expect(find.textContaining('it is made only once'), findsOneWidget);
    rooms
      ..loseAnswer = false
      ..silent = false;
    // the room was reserved after all, so it reads as taken; another one asked for now names the first
    await _tap(tester, _key('room-reserve-room-a'));
    await _tap(tester, _key('room-reserve-submit'));
    expect(find.textContaining('was made after all'), findsOneWidget);
    expect(rooms.sent, hasLength(1), reason: 'the second one waits for a word of theirs');
    await _tap(tester, _key('room-reserve-submit'));
    expect(rooms.sent.toSet(), hasLength(2));
  });

  testWidgets('a manager reserves for a practitioner, or blocks a room for nobody', (tester) async {
    final rooms = _store(_ada);
    await _pump(tester, rooms, size: _desk, permissions: _adaHolds);
    await _fill(tester, purpose: 'business');
    await _tap(tester, _key('room-reserve-submit'));
    expect(rooms.sent, isEmpty, reason: 'whom it is for is asked');
    await _tap(tester, _key('room-reserve-practitioner'));
    await _tap(tester, find.text('Dalia Okafor').last);
    await _tap(tester, _key('room-reserve-submit'));
    expect(find.descendant(of: _key('room-holds'), matching: find.textContaining('Dalia Okafor')), findsOneWidget);

    // the word that it was made has gone, and no longer covers the sheet's buttons
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await _tap(tester, _key('room-reserve-open'));
    await _tap(tester, _key('room-reserve-purpose-not_bookable'));
    expect(_key('room-reserve-practitioner'), findsNothing);
    await _tap(tester, _key('room-reserve-room-a'));
    await _tap(tester, _key('room-reserve-submit'));
    expect(find.descendant(of: _key('room-holds'), matching: find.textContaining('Cleaning or maintenance')), findsOneWidget);
  });

  testWidgets('the hours are changed by the clock, and an end before the start is said', (tester) async {
    final rooms = _store(_emil);
    await _pump(tester, rooms, size: _phone, permissions: _emilHolds);
    await _tap(tester, _key('room-reserve-open'));
    expect(find.byType(RoomReserveTimes), findsOneWidget);
    await _tap(tester, _key('room-reserve-from'));
    final picker = tester.element(find.byType(TimePickerDialog));
    Navigator.of(picker).pop(const TimeOfDay(hour: 15, minute: 30));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _key('room-reserve-from'), matching: find.textContaining('15:30')), findsOneWidget);
    await _tap(tester, _key('room-reserve-purpose-own_work'));
    expect(_key('room-reserve-rooms-later'), findsOneWidget, reason: 'no room is judged for hours that run backwards');
    await _tap(tester, _key('room-reserve-submit'));
    expect(find.text('The end comes after the start.'), findsOneWidget);
    expect(rooms.sent, isEmpty);
  });

  testWidgets('each sheet and question opens from its own opener, and closes changing nothing', (tester) async {
    final rooms = _store(_ada, kept: [_kept('r', 't', RoomPurpose.ownWork)]);
    await _pump(tester, rooms, size: _phone, permissions: _adaHolds);
    final page = tester.element(find.byType(RoomReserveButton));
    final hold = (await rooms.holds('ws-1', from: _tomorrow(0), to: _tomorrow(23))).single;
    for (final (open, key) in <(Future<void> Function(WidgetRef), String)>[
      ((ref) => RoomReserveSheet.open(page, ref, workspaceId: 'ws-1', day: _tomorrow(0)), 'room-reserve-submit'),
      ((ref) => RoomHoldSheet.open(page, ref, workspaceId: 'ws-1', hold: hold), 'room-hold-sheet'),
      ((ref) => RoomHoldSheet.cancel(page, ref, 'ws-1', hold, hold.details!), 'room-hold-cancel-ask'),
    ]) {
      unawaited(open(page as WidgetRef));
      await tester.pumpAndSettle();
      expect(_key(key), findsOneWidget);
      Navigator.of(tester.element(_key(key))).pop();
      await tester.pumpAndSettle();
      expect(_key(key), findsNothing);
    }
    expect(await rooms.holds('ws-1', from: _tomorrow(0), to: _tomorrow(23)), hasLength(1));

    final time = RoomReserveTimes.pickMinute(page, 9 * 60, 'From');
    await tester.pump();
    Navigator.of(tester.element(find.byType(TimePickerDialog))).pop();
    expect(await time, isNull);
  });

  testWidgets('the holder finds their reservation in their own week, marked there', (tester) async {
    final rooms = _store(_emil, kept: [_kept('r', 't', RoomPurpose.ownWork)]);
    await _pump(tester, rooms, size: _phone, permissions: _emilHolds);
    await _tap(tester, _key('roster-scope-mine'));
    expect(find.text('My rooms this week'), findsOneWidget);
    expect(find.descendant(of: _key('room-holds'), matching: find.textContaining('Treatment room')), findsOneWidget);
  });

  testWidgets('a class is planned inside a reservation for the business only', (tester) async {
    final planned = <RoomHold>[];
    final rooms = _store(_ada, kept: [
      _kept('own', 't', RoomPurpose.ownWork),
      _kept('biz', 'a', RoomPurpose.business),
    ]);
    await _pump(tester, rooms, size: _desk, permissions: _adaHolds, plan: (_, _, _, hold) async => planned.add(hold));
    await _tap(tester, find.textContaining('Treatment room ·'));
    expect(_key('room-hold-plan'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, find.textContaining('Studio A ·'));
    expect(find.textContaining('customers see nothing until you publish'), findsOneWidget);
    await _tap(tester, _key('room-hold-plan'));
    expect(planned.single.roomId, 'a');
  });
}
