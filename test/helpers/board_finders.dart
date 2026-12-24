// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The entry called [title] on a board, in whatever form it is shown: found by what a screen reader says first.
Finder boardEntry(String title) => find.bySemanticsLabel(RegExp('^${RegExp.escape(title)}, '));

/// The entry with [id] on a board that draws hours, rows or a month.
Finder boardItem(String id) => find.byKey(ValueKey((id, true)));

/// What a screen reader says of the entry called [title].
String boardEntryWords(WidgetTester tester, String title) => tester.getSemantics(boardEntry(title).first).label;

/// Taps [what] and waits until the screen stands still.
Future<void> press(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// Presses the tool called [name] of a board, beside it or in its menu.
Future<void> pressBoardTool(WidgetTester tester, String name) async {
  final tool = find.byKey(ValueKey('board-tool-$name'));
  if (tool.evaluate().isEmpty) await press(tester, find.byKey(const ValueKey('board-tools-more')));
  await press(tester, tool);
}

/// Carries [what] by [by] with a mouse, in steps as a hand makes them, and lets go.
Future<void> carry(WidgetTester tester, Finder what, Offset by) async {
  final hand = await tester.startGesture(tester.getCenter(what.first), kind: PointerDeviceKind.mouse);
  for (var i = 1; i <= 8; i++) {
    await hand.moveBy(by / 8);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await hand.up();
  await tester.pumpAndSettle();
}
