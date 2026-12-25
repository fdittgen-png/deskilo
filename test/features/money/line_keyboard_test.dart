// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a quote written without a mouse: Tab goes through a row as it is read, and Enter at the end of the last
// row goes on to a new line.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/four_line_quote.dart';

/// Whether the cursor stands in the control [control].
bool _holdsCursor(WidgetTester tester, Finder control) {
  final at = FocusManager.instance.primaryFocus?.context;
  if (at == null) return false;
  return find.descendant(of: control, matching: find.byElementPredicate((e) => e == at)).evaluate().isNotEmpty;
}

/// Presses Enter in the text field of [control].
Future<void> _enter(WidgetTester tester, Finder control) async {
  await tester.showKeyboard(find.descendant(of: control, matching: find.byType(EditableText)));
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await settleLines(tester);
}

void main() {
  const size = Size(1440, 1200);
  // a tablet held upright: the number stands behind the fields, under the row
  const tablet = Size(768, 1200);
  final fifth = find.byKey(const ValueKey('standalone-line-4'));

  testWidgets('Tab goes through a row in the order it is read', (tester) async {
    await openFourLineQuote(tester, size);
    await tester.showKeyboard(find.byKey(const ValueKey('quote-line-0-no')));
    for (final control in [
      lineAt(0, 'description'),
      lineAt(0, 'quantity'),
      lineAt(0, 'unit-field'),
      lineAt(0, 'price'),
      find.byKey(const ValueKey('quote-line-0-down')),
      lineAt(0, 'more'),
      lineAt(0, 'remove'),
      find.byKey(const ValueKey('quote-line-1-no')),
      lineAt(1, 'description'),
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_holdsCursor(tester, control), isTrue, reason: '$control');
    }
  });

  for (final (name, last, page) in [
    ('the price', lineAt(3, 'price'), size),
    ('the line number', find.byKey(const ValueKey('quote-line-3-no')), tablet),
  ]) {
    testWidgets('Enter in $name of the last row adds a line and goes to its first field', (tester) async {
      await openFourLineQuote(tester, page);
      await _enter(tester, last);
      expect(fifth, findsOneWidget);
      expect(_holdsCursor(tester, lineAt(4, 'description')), isTrue);
      // an empty line is written before another follows it
      await _enter(tester, lineAt(4, 'price'));
      expect(find.byKey(const ValueKey('standalone-line-5')), findsNothing);
    });
  }

  testWidgets('Enter in a line number that leads its row only ends the typing', (tester) async {
    await openFourLineQuote(tester, size);
    await _enter(tester, find.byKey(const ValueKey('quote-line-3-no')));
    expect(fifth, findsNothing);
  });

  testWidgets('Enter in a row before the last adds nothing', (tester) async {
    await openFourLineQuote(tester, size);
    await _enter(tester, lineAt(0, 'price'));
    expect(fifth, findsNothing);
  });
}
