// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4424 -- an exact quantity reads in the member's format locale with every
// digit it holds: the decimal separator and the grouping are the locale's, no
// digit is rounded away or added and a negative keeps its sign. The number comes
// without a unit: how a unit reads behind it is said where its plural is known.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Spaces of every width read as one plain space, so the table states the digits.
String _plain(String s) => s.replaceAll(RegExp('[  ]'), ' ');

void main() {
  String q(String locale, String value) => _plain(
    AppFormat(
      locale: locale,
      currencyCode: 'EUR',
    ).quantity(ExactQuantity.parse(value)),
  );

  const table = <String, List<String>>{
    //        1.5     1234.5        0.333333     -2      12
    'en_US': ['1.5', '1,234.5', '0.333333', '-2', '12'],
    'fr_FR': ['1,5', '1 234,5', '0,333333', '-2', '12'],
    'de_DE': ['1,5', '1.234,5', '0,333333', '-2', '12'],
    'es_ES': ['1,5', '1.234,5', '0,333333', '-2', '12'],
    'it_IT': ['1,5', '1.234,5', '0,333333', '-2', '12'],
  };
  for (final MapEntry(key: locale, value: want) in table.entries) {
    test('$locale reads every digit in its own format', () {
      expect([
        for (final v in ['1.5', '1234.5', '0.333333', '-2', '12']) q(locale, v),
      ], want);
    });
  }

  test('#4818 a basket quantity stored as text reads with the locale\'s separator', () {
    String t(String locale, String text) => _plain(AppFormat(locale: locale, currencyCode: 'EUR').quantityText(text));
    expect(t('de_DE', '0.35'), '0,35');
    expect(t('en_US', '0.35'), '0.35');
    expect(t('fr_FR', '2'), '2');
    expect(t('de_DE', 'two'), 'two', reason: 'a text that is not a quantity is shown as it is');
  });

  // #4812 -- a page shows a quantity to at most three decimals, half away from zero; the stored one keeps every digit
  test('a shown quantity is rounded to three decimals, and only the shown one', () {
    String shown(String locale, String value) => _plain(AppFormat(locale: locale, currencyCode: 'EUR').shownQuantity(ExactQuantity.parse(value)));
    expect(shown('de_DE', '0.999999'), '1', reason: 'not 0,999999');
    expect(shown('de_DE', '0.333333'), '0,333');
    expect(shown('en_US', '0.0005'), '0.001', reason: 'half away from zero');
    expect(shown('en_US', '-0.0005'), '-0.001');
    expect(shown('fr_FR', '1234.5'), '1 234,5', reason: 'fewer decimals stay as they are');
    expect(shown('en_US', '12'), '12');
    expect(q('de_DE', '0.333333'), '0,333333', reason: 'a stored quantity is never rounded');
  });
}
