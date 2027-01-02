// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A room that can be booked as a whole is found without seeing the plan: a screen reader meets it by its name and opens
// it. A single touch on such a room, where it has no seats, says how it is booked.
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/plan/presentation/widgets/plan_canvas.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A floor with the meeting room, which is [bookable] as a whole, and no seat.
FloorPlan _floor({required bool bookable}) => FloorPlan(
  levelId: 'level-1',
  offices: [
    Office(
      id: 'room',
      workspaceId: 'ws-1',
      levelId: 'level-1',
      name: 'Meeting room',
      color: 0xFF336699,
      bookableAsWhole: bookable,
      rect: const GridRect(x: 2, y: 2, w: 12, h: 10),
    ),
  ],
  desks: const [],
  seats: const [],
);

void main() {
  /// Shows the floor and gives the rooms that were opened.
  Future<List<String?>> pump(WidgetTester tester, {required bool bookable}) async {
    final opened = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PlanCanvas(
            paintKey: const ValueKey('canvas'),
            plan: _floor(bookable: bookable),
            seatStates: const {},
            seatLabels: const {},
            onSeatTap: (_) {},
            onSpaceDoubleTap: (desk, office) => opened.add(office?.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return opened;
  }

  testWidgets('a screen reader finds the room by its name and opens it', (tester) async {
    final semantics = tester.ensureSemantics();
    final opened = await pump(tester, bookable: true);
    final room = find.semantics.byLabel('Book Meeting room');
    expect(room, findsOne);
    tester.semantics.tap(room);
    await tester.pumpAndSettle();
    expect(opened, ['room']);
    semantics.dispose();
  });

  testWidgets('a single touch on the room says how it is booked, a double one opens it', (tester) async {
    final opened = await pump(tester, bookable: true);
    final box = tester.renderObject<RenderBox>(find.byKey(const ValueKey('canvas')));
    final middle = box.localToGlobal(const Offset(8, 7) * PlanCanvasMetrics.cellSize);
    await tester.tapAt(middle);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.textContaining('Meeting room: tap twice'), findsOneWidget);
    expect(opened, isEmpty);
    await tester.tapAt(middle);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(middle);
    await tester.pumpAndSettle();
    expect(opened, ['room']);
  });

  testWidgets('a room that is not booked as a whole is no button and says nothing', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, bookable: false);
    expect(find.semantics.byLabel('Book Meeting room'), findsNothing);
    final box = tester.renderObject<RenderBox>(find.byKey(const ValueKey('canvas')));
    await tester.tapAt(box.localToGlobal(const Offset(8, 7) * PlanCanvasMetrics.cellSize));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    semantics.dispose();
  });
}
