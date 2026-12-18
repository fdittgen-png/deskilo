// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5231 — the Reserve list as a member reads it: a room reservable as a
// whole by others only is no bare heading; nothing reservable at all is said
// once; a seat taken for part of the browsed window names the part still
// free, and the holder's sheet offers to reserve exactly that part.
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/half_day_windows.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/domain/seat_state_logic.dart';
import 'package:deskilo/features/reservations/presentation/widgets/message_reserver.dart';
import 'package:deskilo/features/reservations/presentation/widgets/seat_list_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _rect = GridRect(x: 0, y: 0, w: 2, h: 2);
final _from = DateTime.utc(2026, 5, 13, 10);
final _to = DateTime.utc(2026, 5, 13, 14);

const _boardroomSeat = Seat(
  id: 's-board',
  workspaceId: 'ws-1',
  deskId: 'd-board',
  name: 'Boardroom',
  x: 0,
  y: 0,
  orientation: SeatOrientation.n,
  chair: 'standard',
  amenities: [],
);

Office _office(String id, String name, {bool whole = false}) => Office(
  id: id,
  workspaceId: 'ws-1',
  levelId: 'l1',
  name: name,
  color: 0,
  bookableAsWhole: whole,
  rect: _rect,
);

/// Boardroom (a table, one seat) and a Meeting room reservable only as a
/// whole, with nothing inside it.
FloorPlan _plan({bool withSeat = true}) => FloorPlan(
  levelId: 'l1',
  offices: [
    _office('o-board', 'Boardroom'),
    _office('o-meet', 'Meeting room', whole: true),
  ],
  desks: const [
    Desk(
      id: 'd-board',
      workspaceId: 'ws-1',
      officeId: 'o-board',
      name: 'Boardroom table',
      rect: _rect,
    ),
  ],
  seats: [if (withSeat) _boardroomSeat],
);

Reservation _held(DateTime start, DateTime end, {String id = 'r1'}) =>
    Reservation(
      id: id,
      workspaceId: 'ws-1',
      memberId: 'm-2',
      seatId: _boardroomSeat.id,
      startsAt: start,
      endsAt: end,
      status: ReservationStatus.reserved,
    );

Future<void> _pumpList(
  WidgetTester tester, {
  required Size size,
  FloorPlan? plan,
  List<Reservation> reservations = const [],
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final floorPlan = FakeFloorPlanRepository()
    ..levels.add(const Level(
      id: 'l1',
      workspaceId: 'ws-1',
      name: 'First floor',
      sortOrder: 0,
    ));
  await pumpApp(
    tester,
    Scaffold(
      body: SeatListView(
        plan: plan ?? _plan(),
        reservations: reservations,
        names: const {'m-2': 'Chiara Rossi'},
        at: _from,
        windowEndOrNull: _to,
        dayOpen: true,
        // A member without the right to reserve whole spaces: no
        // onSpaceTap.
        onSeatTap: (_) {},
      ),
    ),
    overrides: standardTestOverrides(floorPlan: floorPlan),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('the free part of a partly taken window', () {
    HalfDayWindow? offer(List<Reservation> rs, {List<HalfDayWindow>? slots}) =>
        firstBookableStretch(
          (
            plan: _plan(),
            seat: _boardroomSeat,
            reservations: rs,
            from: _from,
            to: _to,
          ),
          slots: slots,
        );

    test('a blocked prefix leaves the rest of the window', () {
      expect(offer([_held(_from, DateTime.utc(2026, 5, 13, 11))]),
          (start: DateTime.utc(2026, 5, 13, 11), end: _to));
    });

    test('overlapping bookings in the middle: the first free end', () {
      expect(
        offer([
          _held(DateTime.utc(2026, 5, 13, 11), DateTime.utc(2026, 5, 13, 12)),
          _held(DateTime.utc(2026, 5, 13, 11, 30),
              DateTime.utc(2026, 5, 13, 13), id: 'r2'),
        ]),
        (start: _from, end: DateTime.utc(2026, 5, 13, 11)),
      );
      // The prefix taken too: the free end after the merged bookings.
      expect(
        offer([
          _held(_from, DateTime.utc(2026, 5, 13, 12)),
          _held(DateTime.utc(2026, 5, 13, 11, 30),
              DateTime.utc(2026, 5, 13, 13), id: 'r2'),
        ]),
        (start: DateTime.utc(2026, 5, 13, 13), end: _to),
      );
    });

    test('a free window is plainly bookable, a taken one has no part', () {
      expect(offer(const []), isNull);
      expect(offer([_held(_from, _to)]), isNull);
    });

    test('a day-based grid offers only a whole half-day inside the free '
        'part', () {
      final morning = (start: _from, end: DateTime.utc(2026, 5, 13, 12));
      final afternoon = (start: DateTime.utc(2026, 5, 13, 12), end: _to);
      expect(
        offer([_held(_from, DateTime.utc(2026, 5, 13, 11))],
            slots: [morning, afternoon]),
        afternoon,
      );
      expect(
        offer([_held(DateTime.utc(2026, 5, 13, 11), _to)],
            slots: [morning, afternoon]),
        isNull,
        reason: 'neither half-day is wholly free',
      );
    });
  });

  for (final size in const [
    Size(360, 800),
    Size(390, 844),
    Size(1366, 768),
    Size(1636, 900),
  ]) {
    testWidgets('member at ${size.width.toInt()}: no bare room heading, the '
        'partly taken seat names its free part', (tester) async {
      await _pumpList(
        tester,
        size: size,
        reservations: [_held(_from, DateTime.utc(2026, 5, 13, 11))],
      );
      expect(find.byKey(const ValueKey('list-office-o-meet')), findsNothing,
          reason: 'reservable as a whole by others only');
      expect(find.byKey(const ValueKey('list-office-o-board')), findsOneWidget);
      final row = find.byKey(const ValueKey('list-seat-s-board'));
      expect(
        find.descendant(of: row, matching: find.textContaining('Free ')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('enlarged text: the free part still reads at 360', (
    tester,
  ) async {
    await _pumpList(
      tester,
      size: const Size(360, 800),
      textScale: 2,
      reservations: [_held(_from, DateTime.utc(2026, 5, 13, 11))],
    );
    expect(find.textContaining('Free '), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a fully taken seat offers no free part', (tester) async {
    await _pumpList(
      tester,
      size: const Size(390, 844),
      reservations: [_held(_from, _to)],
    );
    expect(find.textContaining('Free '), findsNothing);
  });

  testWidgets('nothing reservable for this member: one empty state, no '
      'headings', (tester) async {
    await _pumpList(tester, size: const Size(390, 844),
        plan: _plan(withSeat: false));
    expect(find.text('This level has no seats yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-office-o-meet')), findsNothing);
    expect(find.byKey(const ValueKey('list-office-o-board')), findsNothing);
  });

  for (final size in const [Size(360, 800), Size(1366, 768)]) {
    testWidgets('the holder sheet offers the free part and says so when '
        'chosen at ${size.width.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      bool? reserve;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) => Scaffold(
                body: FilledButton(
                  child: const Text('open'),
                  onPressed: () async => reserve = await showBlockedSpaceSheet(
                    context,
                    ref,
                    (
                      title: 'Boardroom',
                      infoLine: 'Reserved by Chiara Rossi · until 11:00',
                      blocking: _held(_from, DateTime.utc(2026, 5, 13, 11)),
                      name: 'Chiara Rossi',
                      spaceName: 'Boardroom',
                    ),
                    offerMessage: false,
                    freeLabel: 'Reserve the free time, 11:00–14:00',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('blocked-message-reserver')),
          findsNothing);
      final free = find.byKey(const ValueKey('blocked-reserve-free'));
      expect(free, findsOneWidget);
      await tester.tap(free);
      await tester.pumpAndSettle();
      expect(reserve, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
