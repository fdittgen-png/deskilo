// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The floor editor keeps its zoom and its place while tools are taken up and put down.
import 'package:deskilo/core/ui/canvas_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/level_canvas.dart' show pumpCanvas, seedOffice;

/// The transform the canvas is shown with.
Matrix4 _view(WidgetTester tester) =>
    tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value.clone();

/// Zooms the canvas in and moves it, and returns where it then stands.
Future<Matrix4> _zoomAndMove(WidgetTester tester) async {
  final before = _view(tester);
  await tester.tap(find.byKey(const ValueKey('canvas-zoom-in')));
  await tester.pumpAndSettle();
  await tester.dragFrom(tester.getCenter(find.byType(InteractiveViewer)), const Offset(-60, -40));
  await tester.pumpAndSettle();
  final moved = _view(tester);
  expect(moved, isNot(before), reason: 'the canvas was zoomed and moved');
  return moved;
}

void main() {
  for (final size in const [Size(360, 800), Size(1440, 900)]) {
    testWidgets('a tool taken up and put down leaves zoom and place at ${size.width.toInt()} px', (tester) async {
      await pumpCanvas(tester, seed: seedOffice);
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      final placed = await _zoomAndMove(tester);

      await tester.tap(find.byKey(const ValueKey('editor-tool-desk')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('editor-tool-hint')), findsOneWidget);
      expect(_view(tester), placed, reason: 'taken up');

      await tester.tap(find.byKey(const ValueKey('editor-tool-hint-done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('editor-tool-hint')), findsNothing);
      expect(_view(tester), placed, reason: 'put down');
    });
  }

  testWidgets('the button that fits the floor still does so after a tool', (tester) async {
    await pumpCanvas(tester, seed: seedOffice);
    final fitted = _view(tester);
    await _zoomAndMove(tester);
    await tester.tap(find.byKey(const ValueKey('editor-tool-desk')));
    await tester.pumpAndSettle();
    expect(find.byType(CanvasControls), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('canvas-zoom-reset')));
    await tester.pumpAndSettle();
    expect(_view(tester), fitted);
  });
}
