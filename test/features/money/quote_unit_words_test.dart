// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5281 -- a printed quote or order line names a composer unit in the document's language and number, and a unit the
// business named itself as it is stored.
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

QuoteFormats _formats(String language, String formatLocale) {
  final l10n = lookupAppLocalizations(Locale(language));
  return quoteFormatsFor(
    language: language,
    formatLocale: formatLocale,
    currency: 'EUR',
    unitQuantity: (code, count) => composerUnitQuantity(l10n, code, count),
  );
}

String _qty(StandaloneLine line, QuoteFormats format) => documentRow(line, null, format)['qty']! as String;

StandaloneLine _line(String quantity, String code, String label) =>
    StandaloneLine(description: 'Conseil', quantity: quantity, unitCode: code, unitLabel: label, unitPrice: '100');

void main() {
  setUpAll(initializeDateFormatting);

  test('a composer hour written in English prints in French, German and English with its number', () {
    final line = _line('2.5', 'hour', 'hour');
    expect(_qty(line, _formats('fr', 'fr_FR')), '2,5 heures');
    expect(_qty(line, _formats('de', 'de_DE')), '2,5 Stunden');
    expect(_qty(line, _formats('en', 'en_GB')), '2.5 hours');
  });

  test('one of a composer unit is singular, and every composer unit has its words', () {
    final fr = _formats('fr', 'fr_FR');
    expect(_qty(_line('1', 'day', 'day'), fr), '1 jour');
    expect(_qty(_line('3', 'day', 'Tag'), fr), '3 jours');
    expect(_qty(_line('1', 'job', 'job'), _formats('de', 'de_DE')), '1 Auftrag');
    expect(_qty(_line('4', 'piece', 'pièce'), _formats('en', 'en_GB')), '4 pieces');
  });

  test("a unit the business named itself prints as named", () {
    expect(_qty(_line('12', 'km', 'Kilometer'), _formats('fr', 'fr_FR')), '12 Kilometer');
    expect(_qty(_line('2', 'drum', 'drum of cable'), _formats('de', 'de_DE')), '2 drum of cable');
  });

  test('a format without unit words keeps the stored label', () {
    final plain = quoteFormatsFor(language: 'fr', formatLocale: 'fr_FR', currency: 'EUR');
    expect(_qty(_line('2.5', 'hour', 'hour'), plain), '2,5 hour');
  });
}
