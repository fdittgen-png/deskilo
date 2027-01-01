// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A quantity with its unit takes its word from the reader's language and its number from the format of the page: a Swiss
// business read in German has "1.5 Stunden" beside "CHF 12.50", and an English reader of German formats never sees
// "2,000 pieces" for two thousand beside "1.000 pieces" for one thousand. The number is the exact one, never rounded to a
// part more than is left. A document, which gives no format of its own, reads in the format of its language.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_labels.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The text with one plain apostrophe and plain spaces, however the format writes them.
String _plain(String text) => text.replaceAll('’', "'").replaceAll(RegExp('[\u00a0\u202f]'), ' ');

void main() {
  AppLocalizations words(String language) => lookupAppLocalizations(Locale(language));

  test('the word follows the language and the number follows the format, for a unit with a plural and for one without', () {
    const swiss = AppFormat(locale: 'de_CH', currencyCode: 'CHF');
    for (final (quantity, unit, said) in const [
      ('1234.5', 'piece', "1'234.5 Stück"),
      ('1234.5', 'kg', "1'234.5 kg"),
      ('1.5', 'hour', '1.5 Stunden'),
      ('1', 'hour', '1 Stunde'),
    ]) {
      expect(_plain(quantityTextInUnit(words('de'), swiss, quantity, unit)), said);
    }
    const german = AppFormat(locale: 'de_DE', currencyCode: 'EUR');
    expect(quantityTextInUnit(words('en'), german, '2000', 'piece'), '2.000 pieces');
  });

  test('what is left of an order and what was ordered are written alike', () {
    const german = AppFormat(locale: 'de_DE', currencyCode: 'EUR');
    final ordered = purchaseQuantityInUnit(words('en'), german, ExactQuantity.parse('2000'), 'piece');
    expect(words('en').ordersRemainingOf(german.quantity(ExactQuantity.parse('1000')), ordered), allOf(contains('1.000'), contains('2.000 pieces')));
  });

  test('a quantity of four decimals is told whole: rounded it would be more than there is', () {
    for (final language in const ['en', 'de', 'fr', 'es', 'it']) {
      final said = quantityTextInUnit(words(language), AppFormat(locale: language, currencyCode: 'EUR'), '0.6667', 'hour');
      expect(said, contains('6667'), reason: language);
    }
  });

  test('a document without a format of its own reads in the format of its language', () {
    expect(composerUnitQuantity(words('de'), 'hour', 1.5), '1,5 Stunden');
    expect(composerUnitQuantity(words('en'), 'piece', 2000), '2,000 pieces');
    expect(composerUnitQuantity(words('en'), 'crate', 2), isNull, reason: 'a unit the business named itself keeps its own label');
  });
}
