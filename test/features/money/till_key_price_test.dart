// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price on a till key is painted whole: its cents and its unit are on the key at every size and text size, on a
// generated key and on a key of a layout, never smaller than ten pixels. The name is what gets shorter.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;
import 'till_phone_harness.dart';

/// The price of [id] is painted whole inside the key [key], in letters of at least ten pixels.
void _expectWhole(WidgetTester tester, String id, Finder key, String at) {
  final price = tillPart('till-key-price-$id');
  expect(price, findsOneWidget, reason: at);
  final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: price, matching: find.byType(RichText)));
  expect(paragraph.didExceedMaxLines, isFalse, reason: '$at: no line is left out');
  final painted = tester.getRect(price);
  final said = paragraph.text.toPlainText();
  // every letter stands in the room the text was given, so none is cut and none is replaced by dots
  for (final box in paragraph.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: said.length))) {
    expect(box.left, greaterThanOrEqualTo(-0.5), reason: '$at: $said');
    expect(box.right, lessThanOrEqualTo(paragraph.size.width + 0.5), reason: '$at: $said');
    expect(box.bottom, lessThanOrEqualTo(paragraph.size.height + 0.5), reason: '$at: $said');
  }
  final whole = tester.getRect(key);
  expect(painted.left >= whole.left - 0.5 && painted.right <= whole.right + 0.5 && painted.top >= whole.top - 0.5 && painted.bottom <= whole.bottom + 0.5, isTrue,
      reason: '$at: $said at $painted in $whole');
  final style = (paragraph.text as TextSpan).style!;
  final letters = paragraph.textScaler.scale(style.fontSize!) * painted.height / paragraph.size.height;
  expect(letters, greaterThanOrEqualTo(9.99), reason: '$at: $said is painted at $letters');
}

void main() {
  for (final size in tillSizes) {
    for (final text in const [1.0, 1.6]) {
      final at = '${size.width.toInt()}x${size.height.toInt()} text $text';
      testWidgets('$at: the prices of the generated keys are whole', (tester) async {
        await openTillOnAPhone(tester, size: size, text: text);
        for (final id in const ['chair', 'ham', 'oven']) {
          final key = tillPart('till-key-$id');
          await tester.scrollUntilVisible(key, 40, scrollable: find.descendant(of: tillPart('till-keys'), matching: find.byType(Scrollable)).last);
          _expectWhole(tester, id, key, '$at $id');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets("$at: the prices of a layout's keys are whole", (tester) async {
        await openTillOnAPhone(tester, size: size, text: text, layout: TillTestLayout.tools);
        for (final (i, id) in const ['chair', 'ham', 'oven'].indexed) {
          _expectWhole(tester, id, tillPart('till-layout-key-$i'), '$at $id');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (locale, currency) in const [(Locale('de'), 'CHF'), (Locale('fr'), 'XOF'), (Locale('en'), 'MAD'), (Locale('es'), 'USD')]) {
    for (final text in const [1.0, 1.6]) {
      testWidgets('a price in $currency at text $text is whole on a phone', (tester) async {
        await loadRealFonts();
        final items = [
          TillKey(id: 'a', name: 'Wooden folding chair', unit: 'piece', grossMinor: 123456, currency: currency),
          TillKey(id: 'b', name: 'Country ham', unit: 'kg', grossMinor: 12345678, currency: currency, weighed: true, inStock: '12.5'),
        ];
        await pumpApp(
          tester,
          Scaffold(body: TillKeys(items: AsyncValue.data(items), onTap: (_) {}, nothing: const SizedBox())),
          size: const Size(360, 640),
          locale: locale,
          textScale: text,
          theme: DeskiloTheme.light(),
          overrides: standardTestOverrides(),
        );
        await tester.pump();
        for (final id in const ['a', 'b']) {
          _expectWhole(tester, id, tillPart('till-key-$id'), '$currency $id');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
