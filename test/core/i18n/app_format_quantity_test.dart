// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4424 -- an exact quantity reads in the member's format locale with every
// digit it holds: the decimal separator and the grouping are the locale's, no
// digit is rounded away or added, a negative keeps its sign and a unit follows.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Spaces of every width read as one plain space, so the table states the digits.
String _plain(String s) => s.replaceAll(RegExp('[  ]'), ' ');

void main() {
  String q(String locale, String value, {String? unit}) => _plain(
    AppFormat(
      locale: locale,
      currencyCode: 'EUR',
    ).quantity(ExactQuantity.parse(value), unit: unit),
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

  test('a unit follows the number', () {
    expect(q('fr_FR', '1.5', unit: 'kg'), '1,5 kg');
    expect(q('en_US', '1.5', unit: ''), '1.5');
  });

  test('#4818 a basket quantity stored as text reads with the locale\'s separator, its unit after it', () {
    String t(String locale, String text, String unit) =>
        _plain(AppFormat(locale: locale, currencyCode: 'EUR').quantityText(text, unit: unit));
    expect(t('de_DE', '0.35', 'kg'), '0,35 kg');
    expect(t('en_US', '0.35', 'kg'), '0.35 kg');
    expect(t('fr_FR', '2', ''), '2', reason: 'no unit, no trailing space');
    expect(t('de_DE', 'two', 'pc'), 'two pc', reason: 'a text that is not a quantity is shown as it is');
  });

  // #4812 -- a page shows a quantity to at most three decimals, half away from zero; the stored one keeps every digit
  test('a shown quantity is rounded to three decimals, and only the shown one', () {
    String shown(String locale, String value, {String? unit}) =>
        _plain(AppFormat(locale: locale, currencyCode: 'EUR').shownQuantity(ExactQuantity.parse(value), unit: unit));
    expect(shown('de_DE', '0.999999', unit: 'l'), '1 l', reason: 'not 0,999999 l');
    expect(shown('de_DE', '0.333333', unit: 'l'), '0,333 l');
    expect(shown('en_US', '0.0005'), '0.001', reason: 'half away from zero');
    expect(shown('en_US', '-0.0005'), '-0.001');
    expect(shown('fr_FR', '1234.5'), '1 234,5', reason: 'fewer decimals stay as they are');
    expect(shown('en_US', '12'), '12');
    expect(q('de_DE', '0.333333', unit: 'l'), '0,333333 l', reason: 'a stored quantity is never rounded');
  });
}
