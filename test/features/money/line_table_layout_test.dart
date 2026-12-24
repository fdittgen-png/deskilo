// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the lines of a quote stand on the page: rows of a table while there is room for them, cards on a phone. Positions
// are measured, no picture is compared.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../ux/experience_guards.dart' show loadRealFonts;
import 'support/four_line_quote.dart';

/// Whether the fields of line [i] stand side by side, in the order a person reads them.
void _expectRow(WidgetTester tester, int i) {
  final parts = [for (final part in const ['description', 'quantity', 'unit', 'price']) tester.getRect(lineAt(i, part))];
  for (final (before, after) in [for (var p = 1; p < parts.length; p++) (parts[p - 1], parts[p])]) {
    expect(after.left, greaterThanOrEqualTo(before.right), reason: 'the fields of line $i do not cover each other');
    expect(after.center.dy, closeTo(before.center.dy, 1), reason: 'the fields of line $i stand on one line');
  }
}

void main() {
  // words are measured in the app's font: every letter of the test font is a square
  setUpAll(loadRealFonts);

  testWidgets('a quote of four lines shows them all, and the way to add one, without scrolling at 1440 x 900', (tester) async {
    await openFourLineQuote(tester, const Size(1440, 900));
    // the actions of the page stand at its foot, over whatever is below them
    final foot = tester.getRect(find.byKey(const ValueKey('quote-save-draft'))).top;
    for (var i = 0; i < 4; i++) {
      _expectRow(tester, i);
      expect(tester.getRect(find.byKey(ValueKey('standalone-line-$i'))).bottom, lessThanOrEqualTo(foot));
      expect(tester.widget<Text>(lineAt(i, 'total')).data, contains('900.00'));
    }
    expect(tester.getRect(find.byKey(const ValueKey('quote-add-line'))).bottom, lessThanOrEqualTo(foot));
    expect(find.byKey(const ValueKey('quote-lines-head')), findsOneWidget, reason: 'the headings stand once');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the room of a tablet has rows, and each field still says its name to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await openFourLineQuote(tester, const Size(768, 1024));
    _expectRow(tester, 0);
    expect(find.descendant(of: lineAt(0, 'price'), matching: find.text('Unit price')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Unit price')), findsNWidgets(4));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('a phone has a card for each line: the number in its head, quantity and unit side by side, the total last', (tester) async {
    await openFourLineQuote(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('quote-lines-head')), findsNothing);
    final description = tester.getRect(lineAt(0, 'description'));
    final quantity = tester.getRect(lineAt(0, 'quantity'));
    final unit = tester.getRect(lineAt(0, 'unit'));
    expect(tester.getRect(find.byKey(const ValueKey('quote-line-0-no'))).bottom, lessThanOrEqualTo(description.top));
    expect(quantity.top, greaterThanOrEqualTo(description.bottom));
    expect(unit.left, greaterThanOrEqualTo(quantity.right));
    expect(unit.center.dy, closeTo(quantity.center.dy, 1));
    expect(tester.getRect(lineAt(0, 'total')).top, greaterThanOrEqualTo(tester.getRect(lineAt(0, 'price')).bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the day a line is wanted by is a column only while the lines have days of their own', (tester) async {
    await openFourLineQuote(tester, const Size(1440, 900));
    final day = find.byKey(const ValueKey('quote-line-0-wanted-by-field'));
    expect(day, findsNothing);
    await tester.tap(lineAt(0, 'more'));
    await settleLines(tester);
    expect(tester.getRect(day).top, greaterThan(tester.getRect(lineAt(0, 'price')).bottom));
    expect(find.byKey(const ValueKey('quote-line-1-wanted-by-field')), findsNothing);
  });

  testWidgets('lines with days of their own show them without being opened', (tester) async {
    await openFourLineQuote(tester, const Size(1440, 900), dated: true);
    for (var i = 0; i < 4; i++) {
      expect(find.byKey(ValueKey('quote-line-$i-wanted-by-field')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  for (final width in const [390.0, 768.0]) {
    testWidgets('German at twice the size of text keeps every line inside a page of $width px', (tester) async {
      await openFourLineQuote(tester, Size(width, 900), locale: 'de', scale: 2, dated: true);
      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(lineAt(i, 'more'));
        await tester.tap(lineAt(i, 'more'));
        await settleLines(tester);
        final line = tester.getRect(find.byKey(ValueKey('standalone-line-$i')));
        expect(line.left, greaterThanOrEqualTo(0));
        expect(line.right, lessThanOrEqualTo(width));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
