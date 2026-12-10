// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 C -- the layout canvas at 390, 1024 and 1440: a long press drags a cell to a free place; a drop onto another
// cell, or off the grid, leaves it where it was, with the ghost in the error colour meanwhile; the handle widens the
// selected cell and stops at the grid's edge; the arrow keys step the selected cell as the buttons do; each cell reads
// its kind, place and span to a screen reader. The editor shows a preview of the draft beside the grid on a wide window
// and under a toggle on a phone, taking no tap, and the canvas, the catalogue and the preview each open their own help.
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/domain/till_layout_edits.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_canvas.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_screen.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A 4 x 4 grid: the basket at 0,0 (2 x 2), an item key at 3,0.
TillGrid _grid() {
  var g = addCell(const TillGrid(cols: 4, rows: 4), TillWidgetKind.basket)!;
  g = addCell(
    g,
    TillWidgetKind.itemKey,
    params: const {'item_id': 'i1', 'label': 'Bread'},
  )!;
  return moveCellTo(g, 1, 3, 0)!;
}

class _Calls {
  final moves = <(int, int, int)>[];
  final resizes = <(int, int, int)>[];
  final steps = <TillCellStep>[];
  int? selected;
}

Future<_Calls> _canvas(WidgetTester tester, Size size, {int? selected}) async {
  final calls = _Calls()..selected = selected;
  await pumpApp(
    tester,
    StatefulBuilder(
      // aligned, so the canvas keeps the height of its rows instead of the screen's
      builder: (context, setState) => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: TillLayoutCanvas(
            grid: _grid(),
            selected: calls.selected,
            onSelect: (i) => setState(() => calls.selected = i),
            onMove: (i, c, r) => calls.moves.add((i, c, r)),
            onResize: (i, c, r) => calls.resizes.add((i, c, r)),
            onStep: calls.steps.add,
          ),
        ),
      ),
    ),
    size: size,
  );
  await tester.pump();
  return calls;
}

/// One grid step in pixels: a column and a row of the canvas.
Offset _step(WidgetTester tester, {int cols = 0, int rows = 0}) {
  final box = tester.getSize(find.byKey(const ValueKey('till-layout-canvas')));
  return Offset(cols * box.width / 4, rows * box.height / 4);
}

Future<void> _longDrag(
  WidgetTester tester,
  Finder from,
  Offset by, {
  void Function()? midway,
}) async {
  final g = await tester.startGesture(tester.getCenter(from));
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  await g.moveBy(by / 2);
  await tester.pump();
  await g.moveBy(by / 2);
  await tester.pump();
  midway?.call();
  await g.up();
  await tester.pump();
}

void main() {
  for (final size in const [Size(390, 800), Size(1024, 900), Size(1440, 900)]) {
    group('the canvas at ${size.width.toInt()}', () {
      testWidgets('a long press drags a cell to a free place', (tester) async {
        final calls = await _canvas(tester, size);
        await _longDrag(
          tester,
          find.byKey(const ValueKey('till-layout-cell-0')),
          _step(tester, cols: 1, rows: 2),
        );
        expect(calls.moves, [(0, 1, 2)]);
        expect(
          calls.selected,
          0,
          reason: 'the dragged cell is the selected one',
        );
      });

      testWidgets(
        'a drop onto another cell goes back, the ghost in the error colour meanwhile',
        (tester) async {
          final calls = await _canvas(tester, size);
          await _longDrag(
            tester,
            find.byKey(const ValueKey('till-layout-cell-0')),
            _step(tester, cols: 2),
            midway: () => expect(
              find.byKey(const ValueKey('till-layout-ghost-refused')),
              findsOneWidget,
            ),
          );
          expect(calls.moves, isEmpty);
          expect(
            find.byKey(const ValueKey('till-layout-ghost-refused')),
            findsNothing,
          );
        },
      );

      testWidgets('the handle widens the selected cell and stops at the edge', (
        tester,
      ) async {
        final calls = await _canvas(tester, size, selected: 0);
        await tester.drag(
          find.byKey(const ValueKey('till-layout-resize')),
          _step(tester, rows: 1),
        );
        await tester.pump();
        expect(calls.resizes, [(0, 2, 3)]);
        await tester.drag(
          find.byKey(const ValueKey('till-layout-resize')),
          _step(tester, rows: 3),
        );
        await tester.pump();
        expect(
          calls.resizes,
          hasLength(1),
          reason: 'past the bottom edge nothing changes',
        );
      });

      testWidgets(
        'the arrow keys step the selected cell; a step that does not fit is not sent',
        (tester) async {
          final calls = await _canvas(tester, size);
          await tester.tap(find.byKey(const ValueKey('till-layout-cell-0')));
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          expect(calls.steps, [
            TillCellStep.down,
            TillCellStep.taller,
          ], reason: 'left of column 0 is off the grid');
        },
      );

      testWidgets('each cell reads its kind, place and span', (tester) async {
        await _canvas(tester, size);
        expect(
          find.bySemanticsLabel(RegExp(r'^Bread, column 4, row 1, 1 by 1$')),
          findsOneWidget,
        );
      });
    });

    group('the editor at ${size.width.toInt()}', () {
      testWidgets(
        'a preview of the draft, beside the grid or under a toggle, taking no tap; its help and the canvas help',
        (tester) async {
          await pumpApp(
            tester,
            const TillLayoutScreen(
              workspaceId: 'ws-1',
              tillId: 'till-1',
              tillName: 'Front counter',
            ),
            size: size,
            overrides: [
              ...standardTestOverrides(),
              tillLayoutPortProvider.overrideWithValue(DemoTillLayouts()),
            ],
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(
            find.byKey(const ValueKey('till-layout-template-bakery')),
          );
          await tester.pump(const Duration(milliseconds: 300));
          if (size.width < 840) {
            expect(
              find.byKey(const ValueKey('till-layout-preview')),
              findsNothing,
            );
            await tester.ensureVisible(
              find.byKey(const ValueKey('till-layout-preview-toggle')),
            );
            await tester.tap(
              find.byKey(const ValueKey('till-layout-preview-toggle')),
            );
            await tester.pump();
          }
          expect(
            find.byKey(const ValueKey('till-layout-preview')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('till-layout-preview')),
              matching: find.byType(IgnorePointer),
            ),
            findsWidgets,
          );
          final anchors = {
            for (final d in tester.widgetList<HelpDot>(find.byType(HelpDot)))
              d.anchor,
          };
          expect(
            anchors,
            containsAll([
              MoneyHelpAnchor.moneyTillLayoutCanvas,
              MoneyHelpAnchor.moneyTillLayoutPreview,
            ]),
          );
        },
      );

      testWidgets('the catalogue opens its own help', (tester) async {
        await pumpApp(
          tester,
          const TillLayoutScreen(
            workspaceId: 'ws-1',
            tillId: 'till-1',
            tillName: 'Front counter',
          ),
          size: size,
          overrides: [
            ...standardTestOverrides(),
            tillLayoutPortProvider.overrideWithValue(DemoTillLayouts()),
          ],
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(
          find.byKey(const ValueKey('till-layout-template-bakery')),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.ensureVisible(find.byKey(const ValueKey('till-layout-add')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('till-layout-add')));
        await tester.pumpAndSettle();
        expect({
          for (final d in tester.widgetList<HelpDot>(find.byType(HelpDot)))
            d.anchor,
        }, contains(MoneyHelpAnchor.moneyTillLayoutCatalogue));
      });
    });
  }
}
