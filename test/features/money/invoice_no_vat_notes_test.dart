// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a printed invoice charges no VAT: outside the Union the note fits what is sold, and a note the seller's country has words for
// is printed in those words, with the language of the document beside it when it is another.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/building_abroad_documents.dart';

/// The words of [language], and what a document in it reads.
({AppLocalizations l10n, ReportStrings strings}) _words(String language) {
  final l10n = lookupAppLocalizations(Locale(language));
  return (l10n: l10n, strings: reportStringsOf(l10n, formatLocale: null));
}

/// The lines of the note on [invoice], printed in [language].
List<String> _note(Invoice invoice, String language) => '${invoiceReportData(
  _words(language).strings,
  invoice,
  reference: ActiveTaxReference.current,
  proforma: false,
  copy: false,
)['exemption_reason']}'.split('\n');

/// The words of the seller's country for [key], as the tax reference holds them.
String _law(String key, String country) => ActiveTaxReference.current.mentionFor(key, country)!;

/// Goods for a customer outside the Union.
final _goods = abroadLine(10000, category: 'G', supply: 'goods');

/// A service for a customer outside the Union.
final _service = abroadLine(4000, category: 'G');

void main() {
  const languages = ['de', 'en', 'es', 'fr', 'it'];

  test('exported goods are called goods in every language, and no service', () {
    for (final language in languages) {
      final invoice = abroadInvoice('ES', 'US', [_goods]);
      expect(_note(invoice, language), [_words(language).l10n.invoiceNoVatGoodsExported], reason: language);
    }
  });

  test('a service outside the Union keeps the words of the seller, the reader beside them in another language', () {
    final invoice = abroadInvoice('ES', 'US', [_service]);
    expect(_note(invoice, 'es'), [_law('export', 'ES')]);
    for (final language in languages.where((l) => l != 'es')) {
      expect(_note(invoice, language), [_law('export', 'ES'), _words(language).l10n.invoiceNoVatServicesOutside], reason: language);
    }
  });

  test('goods and services on one invoice are both named', () {
    final invoice = abroadInvoice('ES', 'US', [_goods, _service]);
    for (final language in languages) {
      expect(_note(invoice, language), [_law('export', 'ES'), _words(language).l10n.invoiceNoVatGoodsAndServicesOutside], reason: language);
    }
  });

  test('a credit note of exported goods says what the invoice said', () {
    final credit = abroadInvoice('ES', 'US', [abroadLine(-10000, category: 'G', supply: 'goods')]);
    expect(_note(credit, 'en'), [_words('en').l10n.invoiceNoVatGoodsExported]);
  });

  test('a country without words of its own prints the shared English ones, once for an English reader', () {
    final shared = _law('export', '');
    expect(_note(abroadInvoice('PL', 'US', [_service]), 'en'), [shared]);
    expect(_note(abroadInvoice('PL', 'US', [_service]), 'fr'), [shared, _words('fr').l10n.invoiceNoVatServicesOutside]);
    expect(_note(abroadInvoice('PL', 'US', [_goods, _service]), 'fr'), [_words('fr').l10n.invoiceNoVatGoodsAndServicesOutside]);
  });

  group('a reverse charge', () {
    test('is said in the words of the country, with the language of the document beside it', () {
      for (final country in ['ES', 'DE', 'IT']) {
        final invoice = abroadInvoice(country, country == 'DE' ? 'IT' : 'DE', [abroadLine(10000)]);
        expect(_note(invoice, country.toLowerCase()), [_law('reverse_charge', country)], reason: country);
        expect(_note(invoice, 'fr'), [_law('reverse_charge', country), _words('fr').l10n.invoiceNoVatReverseCharge], reason: country);
      }
    });

    test('a Polish seller prints the words its law prescribes', () {
      final invoice = abroadInvoice('PL', 'DE', [abroadLine(10000)]);
      for (final language in languages) {
        expect(_note(invoice, language), ['odwrotne obciążenie', _words(language).l10n.invoiceNoVatReverseCharge], reason: language);
      }
    });
  });
}
