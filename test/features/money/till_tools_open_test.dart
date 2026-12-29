// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The controls of a laid-out till on a phone: a tool whose cell is too small opens in full size over the till with keys a
// thumb finds, and works on what it would have worked on in its cell; the words of the function keys are whole; what the
// till asks fits over an open keyboard.
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_words.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_tool_cell.dart' show TillToolSheet;
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

import 'till_phone_harness.dart';

final _en = AppLocalizationsEn();

/// The keys of a pad whose names start with [prefix]; the line that shows what is typed is no key.
Iterable<Element> _keysOf(String prefix) => find
    .byWidgetPredicate((w) => w is ButtonStyleButton && w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix))
    .evaluate();

/// Taps [key] once it is in sight.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(tillPart(key));
  await tester.pump();
  await tester.tap(tillPart(key));
  await tillSettle(tester);
}

void main() {
  for (final (size, text) in const [(Size(360, 640), 1.0), (Size(360, 640), 1.6), (Size(390, 844), 1.0), (Size(844, 390), 1.0)]) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} text $text: a tool opens over the till with keys of 48, all of them in sight', (tester) async {
      await openTillOnAPhone(tester, size: size, text: text, layout: TillTestLayout.tools, lines: 1);
      for (final (kind, prefix) in const [(TillWidgetKind.keypad, 'till-keypad-'), (TillWidgetKind.calculator, 'till-calc-')]) {
        final key = tillPart('till-tool-${kind.wire}');
        // larger words make higher rows: the keypad then has the room in its cell
        final opens = key.evaluate().isNotEmpty;
        if (text == 1) expect(opens, isTrue, reason: 'three rows of a phone are too low for ${kind.name}');
        if (opens) expect(find.descendant(of: key, matching: find.text(tillWidgetName(_en, kind))), findsOneWidget, reason: 'the key says what it opens');
        await openTillTool(tester, kind);
        final keys = _keysOf(prefix);
        expect(keys.length, greaterThan(10));
        for (final k in keys) {
          final box = tester.getRect(find.byElementPredicate((e) => e == k));
          expect(box.shortestSide, greaterThanOrEqualTo(47.9), reason: '${k.widget.key} is ${box.size}');
          final lowest = tester.hitTestOnBinding(box.bottomCenter - const Offset(0, 3)).path.map((e) => e.target);
          if (opens) expect(lowest.contains(k.renderObject), isTrue, reason: '${k.widget.key} at $box is cut');
        }
        expect(tester.takeException(), isNull);
        if (!opens) continue;
        Navigator.of(keys.first).pop();
        await tillSettle(tester);
        expect(_keysOf(prefix), isEmpty, reason: 'closed, the till is back');
      }
    });
  }

  testWidgets('the number typed on the opened keypad is said on its key and goes with the next item; closed without one, nothing goes', (tester) async {
    await openTillOnAPhone(tester, size: const Size(360, 640), layout: TillTestLayout.tools);
    await openTillTool(tester, TillWidgetKind.keypad);
    expect(find.byType(TillToolSheet), findsOneWidget);
    await closeTillKeypad(tester);
    expect(tillPart('till-tool-typed'), findsNothing);
    await openTillTool(tester, TillWidgetKind.keypad);
    await _tap(tester, 'till-keypad-3');
    await closeTillKeypad(tester);
    expect(tester.widget<Text>(tillPart('till-tool-typed')).data, '3');
    await _tap(tester, 'till-layout-key-3');
    expect(tillSessionOf(tester).state.value.lines.single.quantity, '3');
    expect(tillPart('till-tool-typed'), findsNothing, reason: 'used once');
  });

  testWidgets('opened while the scan field has the focus, the keypad types into it', (tester) async {
    await openTillOnAPhone(tester, size: const Size(390, 844), layout: TillTestLayout.tools, scan: true);
    await openTillTool(tester, TillWidgetKind.keypad);
    for (final k in ['4', '0', '6']) {
      await _tap(tester, 'till-keypad-$k');
    }
    await closeTillKeypad(tester);
    expect(tester.widget<EditableText>(find.descendant(of: tillPart('till-scan'), matching: find.byType(EditableText))).controller.text, '406');
    await _tap(tester, 'till-layout-key-3');
    expect(tillSessionOf(tester).state.value.lines.single.quantity, '1', reason: 'and not the quantity of the next item');
  });

  testWidgets('no cash note is offered over an empty basket; with a line they open and a note pays the sale', (tester) async {
    await openTillOnAPhone(tester, size: const Size(360, 640), layout: TillTestLayout.tools);
    final notes = find.byWidgetPredicate((w) => w is ActionChip && '${w.key}'.contains('till-layout-note-'));
    await openTillTool(tester, TillWidgetKind.cashNotes);
    expect(notes, findsNothing);
    await _tap(tester, 'till-layout-key-3');
    await openTillTool(tester, TillWidgetKind.cashNotes);
    expect(notes, findsWidgets);
    await tester.ensureVisible(notes.first);
    await tester.pump();
    await tester.tap(notes.first);
    await tillSettle(tester);
    expect(tillSessionOf(tester).state.value.sold, isNotNull);
    expect(tillPart('till-next').hitTestable(), findsOneWidget, reason: 'the next customer is in sight');
  });

  for (final size in tillSizes) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()}: the words of the function keys are whole', (tester) async {
      for (final text in const [1.0, 1.6]) {
        await tester.pumpWidget(const SizedBox());
        await openTillOnAPhone(tester, size: size, text: text, layout: TillTestLayout.tools, lines: 1, locale: const Locale('de'));
        final keys = find.descendant(of: tillPart('till-layout-keys'), matching: find.byWidgetPredicate((w) => w is FilledButton || w is OutlinedButton));
        for (final p in tester.renderObjectList<RenderParagraph>(find.descendant(of: keys, matching: find.byType(RichText)))) {
          final words = p.text.toPlainText();
          // an item's name may be shortened, its price is read in the test of the prices
          if (tillGoods.any((g) => words == g.name)) continue;
          expect(p.didExceedMaxLines, isFalse, reason: '$words at $text');
        }
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final text in const [1.0, 1.6]) {
    testWidgets('at text $text what the till asks fits over an open keyboard', (tester) async {
      await openTillOnAPhone(tester, size: const Size(360, 640), text: text, layout: TillTestLayout.tools, lines: 1);
      Future<void> asked(String field) async {
        expect(tillPart(field), findsOneWidget);
        await tillKeyboardOpen(tester);
        expect(tester.takeException(), isNull, reason: field);
        Navigator.of(tester.element(tillPart(field))).pop();
        await tillSettle(tester);
        await tillKeyboardOpen(tester, open: false);
      }

      await _tap(tester, 'till-layout-key-1');
      await asked('till-quantity');
      await openTillTool(tester, TillWidgetKind.customerNote);
      // the opened tool's, not the one under the lines of the basket
      await tester.tap(tillPart('till-note-edit').last);
      await tillSettle(tester);
      await asked('till-note-field');
      Navigator.of(tester.element(tillPart('till-note-edit').last)).pop();
      await tillSettle(tester);
      await _tap(tester, 'till-pay');
      await asked('till-cash-given');
    });
  }
}
