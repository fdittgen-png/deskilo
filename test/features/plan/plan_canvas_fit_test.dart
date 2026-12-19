// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4822 — the floor plan opens fitted to its area: on a phone (390) and on
// a desk (1440) every room and seat of the Demo's ground floor is inside the
// canvas, and a fitted plan shows no scrollbar. Zoomed past its area, the
// bars come back, and the reset fits it again.
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/dataset/demo_plan_seed.dart';
import 'package:deskilo/core/ui/canvas_scrollbar.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/presentation/widgets/plan_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<FloorPlan> _demoGroundFloor() {
  final repository = FakeFloorPlanRepository();
  seedDemoPlan(repository);
  return repository.fetchPlan(repository.levels.single.id);
}

Future<void> _pump(WidgetTester tester, FloorPlan plan, Size size) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: PlanCanvas(
        paintKey: const ValueKey('fit-test-canvas'),
        plan: plan,
        seatStates: const {},
        seatLabels: const {},
        onSeatTap: (_) {},
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// The plan's used area as it lands on screen.
Rect _shownPlan(WidgetTester tester, FloorPlan plan) {
  final viewer =
      tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
  final m = viewer.transformationController!.value;
  // entry(0, 0), not getMaxScaleOnAxis: that also reads the unit z axis.
  final scale = m.entry(0, 0);
  final t = m.getTranslation();
  final b = plan.usedBounds!;
  const cell = PlanCanvasMetrics.cellSize;
  final origin = tester.getTopLeft(find.byType(InteractiveViewer));
  return Rect.fromLTWH(
    origin.dx + t.x + b.x * cell * scale,
    origin.dy + t.y + b.y * cell * scale,
    b.w * cell * scale,
    b.h * cell * scale,
  );
}

Iterable<CanvasScrollbar> _bars(WidgetTester tester, {required bool h}) =>
    tester
        .widgetList<CanvasScrollbar>(find.byType(CanvasScrollbar))
        .where((bar) => bar.horizontal == h);

void main() {
  for (final size in const [Size(390, 844), Size(1440, 735)]) {
    testWidgets('at ${size.width.toInt()} px the plan opens fitted, without '
        'a scrollbar', (tester) async {
      final plan = await _demoGroundFloor();
      await _pump(tester, plan, size);
      final area = tester.getRect(find.byType(InteractiveViewer));
      final shown = _shownPlan(tester, plan);
      expect(area.contains(shown.topLeft), isTrue, reason: '$shown in $area');
      expect(area.contains(shown.bottomRight - const Offset(1, 1)), isTrue,
          reason: '$shown in $area');
      // Fitted: it fills one side of its area, not a strip in a corner.
      expect(
        shown.width / area.width > 0.8 || shown.height / area.height > 0.8,
        isTrue,
        reason: '$shown in $area',
      );
      expect(_bars(tester, h: true), isEmpty);
      expect(_bars(tester, h: false), isEmpty);
    });
  }

  testWidgets('zoomed past its area the bars come back; reset fits again',
      (tester) async {
    final plan = await _demoGroundFloor();
    await _pump(tester, plan, const Size(1440, 735));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('canvas-zoom-in')));
      await tester.pumpAndSettle();
    }
    expect(
      [..._bars(tester, h: true), ..._bars(tester, h: false)],
      isNotEmpty,
    );

    await tester.tap(find.byKey(const ValueKey('canvas-zoom-reset')));
    await tester.pumpAndSettle();
    expect(_bars(tester, h: true), isEmpty);
    expect(_bars(tester, h: false), isEmpty);
  });
}
