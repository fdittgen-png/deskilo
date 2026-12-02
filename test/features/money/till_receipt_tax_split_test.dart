// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 -- the till's receipt as a document states the tax by VAT rate, as its roll does: the `receipt_tax_split` rows
// of the report data carry each rate's words and tax, and a copy printed from the frozen receipt fills them from its tax
// breakdown when it holds more than one rate; one rate prints none.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_report_data.dart';
import 'package:deskilo/features/money/presentation/till_web_print.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _en = AppLocalizationsEn();
const _format = AppFormat(locale: 'en', currencyCode: 'EUR');

Map<String, Object?> _frozen(List<Map<String, Object?>> breakdown) => {
  'version': 1,
  'number': 'R-00001',
  'currency': 'EUR',
  'price_basis': 'gross',
  'issued_at': '2026-12-02T09:41:00Z',
  'lines': const <Object?>[],
  'totals': {
    'net_minor': '0',
    'tax_minor':
        '${breakdown.fold<int>(0, (a, t) => a + int.parse('${t['tax_minor']}'))}',
    'gross_minor':
        '${breakdown.fold<int>(0, (a, t) => a + int.parse('${t['gross_minor']}'))}',
    'currency': 'EUR',
  },
  'tax_breakdown': breakdown,
  'operation': {
    'country': 'FR',
    'operation': 'issue_receipt',
    'regime': 'none',
    'adapter': 'counter_receipt_v1',
  },
};

Map<String, Object?> _rate(String percent, int tax, int gross) => {
  'percent': percent,
  'net_minor': '${gross - tax}',
  'tax_minor': '$tax',
  'gross_minor': '$gross',
};

ReceiptPrint _copy(List<Map<String, Object?>> breakdown) => counterReceiptPrint(
  _en,
  _format,
  CounterReceiptDocument.decode(_frozen(breakdown)),
  business: 'Shop',
  copy: 1,
);

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('the report data carries each rate with its tax, and none when the receipt states one', () {
    const split = ReceiptPrint(
      business: 'Shop',
      title: 'Recorded offline',
      issuedAt: '2026-12-02 09:41',
      lines: [],
      taxLabel: 'of which tax',
      tax: '1.20',
      taxSplit: [
        (label: 'of which tax at 20%', amount: '1.00'),
        (label: 'of which tax at 5.5%', amount: '0.20'),
      ],
      totalLabel: 'TOTAL',
      total: '9.00',
      tenders: [],
    );
    expect(tillReportData(split)['receipt_tax_split'], [
      {'label': 'of which tax at 20%', 'amount': '1.00'},
      {'label': 'of which tax at 5.5%', 'amount': '0.20'},
    ]);
    expect(
      tillReportData(_copy([_rate('20', 100, 600)]))['receipt_tax_split'],
      isEmpty,
    );
  });

  test('a copy from the frozen receipt states the tax by rate when it holds more than one', () {
    final two = _copy([_rate('20', 100, 600), _rate('5.5', 20, 384)]);
    expect(two.taxSplit.map((t) => t.label), [
      _en.tillOfflineTaxAt('20%'),
      _en.tillOfflineTaxAt('5.5%'),
    ]);
    expect(two.taxSplit.map((t) => t.amount), ['€1.00', '€0.20']);
    expect(two.tax, '€1.20');
    expect(_copy([_rate('20', 100, 600)]).taxSplit, isEmpty);
  });
}
