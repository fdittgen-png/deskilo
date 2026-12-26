// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every seat of the floor stands clear of the floor choice and the zoom buttons
// on a phone, whichever way it is held, on an open and on a closed day: a seat
// under a control can be neither seen nor chosen.
import 'package:deskilo/core/demo/dataset/demo_plan_seed.dart';
import 'package:deskilo/core/ui/canvas_zoom_cluster.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/presentation/widgets/plan_canvas.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/screens/reserve_hub.dart' show pumpHub;
import '../../helpers/test_clock.dart';

const _tall = Size(390, 844);
const _small = Size(360, 640);

/// The hub's floor with four seats in a row, the last one at the top right.
class _FourSeats extends FakeFloorPlanRepository {
  var _seeding = false;

  @override
  void seedSmallPlan({String workspaceId = 'ws-1'}) {
    if (_seeding) return super.seedSmallPlan(workspaceId: workspaceId);
    _seeding = true;
    seedDemoPlan(this);
  }
}

/// Where [seat] is on the screen.
Rect _onScreen(WidgetTester tester, Seat seat) {
  final canvas = find.byKey(const ValueKey('reserve-plan-canvas'));
  final origin = tester.getTopLeft(canvas);
  final scale = (tester.getTopRight(canvas).dx - origin.dx) / PlanCanvasMetrics.size.width;
  const cell = PlanCanvasMetrics.cellSize;
  final at = seat.footprint;
  return Rect.fromLTWH(
    origin.dx + at.x * cell * scale,
    origin.dy + at.y * cell * scale,
    at.w * cell * scale,
    at.h * cell * scale,
  );
}

/// Expects all of [seats] inside the plan's area and clear of its controls.
void _expectClear(WidgetTester tester, List<Seat> seats, String when) {
  final area = tester.getRect(find.byType(PlanCanvas));
  final controls = [
    tester.getRect(find.byType(LevelSelector)),
    tester.getRect(find.byType(CanvasZoomCluster)),
  ];
  expect(seats, hasLength(4));
  for (final seat in seats) {
    final shown = _onScreen(tester, seat);
    expect(area.contains(shown.topLeft) && area.contains(shown.bottomRight), isTrue,
        reason: '$when: ${seat.name} at $shown in $area');
    for (final control in controls) {
      expect(shown.overlaps(control), isFalse, reason: '$when: ${seat.name} at $shown under $control');
    }
  }
}

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
}

void main() {
  final closedToday = [for (var d = 1; d <= 7; d++) if (d != kTestNow.weekday) d];

  for (final size in const [_tall, _small]) {
    for (final open in const [true, false]) {
      testWidgets('${size.width.toInt()} x ${size.height.toInt()}, ${open ? 'open' : 'closed'} day: every seat is clear, '
          'at first and after the reset', (tester) async {
        final plans = _FourSeats();
        await pumpHub(tester, size: size, floorPlans: plans, twoLevels: true,
            openWeekdays: open ? const [1, 2, 3, 4, 5, 6, 7] : closedToday);
        final seats = plans.seats.take(4).toList();
        _expectClear(tester, seats, 'at first');
        await tester.tap(find.byKey(const ValueKey('canvas-zoom-in')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('canvas-zoom-reset')));
        await tester.pumpAndSettle();
        _expectClear(tester, seats, 'after the reset');
        // The list stays the other way to the same seats.
        await tester.tap(find.byKey(const ValueKey('reserve-seat-view-switch')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('reserve-list-view')), findsOneWidget);
        final last = find.byKey(ValueKey('list-seat-${seats.last.id}'));
        await tester.scrollUntilVisible(last, 100,
            scrollable: find
                .descendant(of: find.byKey(const ValueKey('reserve-list-view')), matching: find.byType(Scrollable))
                .first);
        expect(last, findsOneWidget);
      });
    }
  }

  testWidgets('a smaller screen, a turned one and the first again keep every seat clear, the day and the floor',
      (tester) async {
    final plans = _FourSeats();
    await pumpHub(tester, size: _tall, floorPlans: plans, twoLevels: true);
    final seats = plans.seats.take(4).toList();
    String day() => tester
        .widgetList<Text>(find.descendant(
            of: find.byKey(const ValueKey('reserve-date-button')), matching: find.byType(Text)))
        .map((t) => t.data)
        .join();
    String floor() => tester.widget<LevelSelector>(find.byType(LevelSelector)).current.id;
    final (firstDay, firstFloor) = (day(), floor());
    for (final size in [_small, _small.flipped, _tall.flipped, _tall]) {
      await _resize(tester, size);
      _expectClear(tester, seats, '$size');
      expect(floor(), firstFloor);
      expect(day(), firstDay);
    }
  });

  testWidgets('on a small phone a tap on the corner seat opens its booking', (tester) async {
    final plans = _FourSeats();
    await pumpHub(tester, size: _small, floorPlans: plans, twoLevels: true);
    await tester.tapAt(_onScreen(tester, plans.seats[3]).center);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.textContaining('A4'), findsWidgets);
  });
}
