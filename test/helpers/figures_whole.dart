// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a figure on screen can be read: on one line, no character past its
// own box, and its box inside the window. A `Text` holds its whole string in
// the tree whatever is painted, so a finder by text proves nothing of it.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Why the text [paragraph] draws cannot be read whole on one line, or null when it can.
String? _broken(RenderParagraph paragraph, Size window) {
  final text = paragraph.text.toPlainText();
  if (text.isEmpty) return null;
  final boxes = paragraph.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length));
  final lines = {for (final b in boxes) b.top.round()};
  if (lines.length > 1) return '"$text" stands on ${lines.length} lines';
  final whole = paragraph.getMaxIntrinsicWidth(double.infinity);
  if (paragraph.didExceedMaxLines || whole > paragraph.size.width + 0.5) {
    return '"$text" is cut: $whole wide in ${paragraph.size.width}';
  }
  // where it is painted, which is smaller than it is laid out where something scales it down
  final at = MatrixUtils.transformRect(paragraph.getTransformTo(null), Offset.zero & paragraph.size);
  if (at.left < -0.5 || at.right > window.width + 0.5) return '"$text" leaves the window: $at';
  return null;
}

/// What is wrong with the texts [finder] finds, one line each; empty when every one stands whole on one line.
List<String> figureProblems(WidgetTester tester, Finder finder) {
  final window = tester.view.physicalSize / tester.view.devicePixelRatio;
  return [
    for (final e in find.descendant(of: finder, matching: find.byType(RichText), matchRoot: true).evaluate())
      if (e.renderObject case final RenderParagraph p) ?_broken(p, window),
  ];
}
