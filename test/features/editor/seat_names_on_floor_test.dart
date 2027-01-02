// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The floor plan in the editor says which seat is which without opening each one.
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/presentation/widgets/floor_plan_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/level_canvas.dart';

void main() {
  testWidgets('every seat carries its name on the floor', (tester) async {
    final plans = await pumpCanvas(
      tester,
      seed: (plans, level) async {
        final office = await plans.createOffice(
          workspaceId: 'ws-1',
          levelId: level,
          name: 'Room',
          color: 0xFF336699,
          bookableAsWhole: false,
          rect: const GridRect(x: 1, y: 1, w: 20, h: 16),
        );
        final desk = await plans.createDesk(
          workspaceId: 'ws-1',
          officeId: office.id,
          name: 'Desk',
          rect: const GridRect(x: 3, y: 3, w: 8, h: 4),
        );
        await plans.createSeat(
          workspaceId: 'ws-1',
          deskId: desk.id,
          name: 'Window',
          x: 3,
          y: 3,
          orientation: SeatOrientation.n,
        );
      },
    );
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<FloorPlanPainter>()
        .first;
    expect(painter.seatLabels, {plans.seats.single.id: 'Window'});
  });
}
