// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4873 -- the receipt shown, shared and reprinted from its frozen document says how it was paid: each accepted tender
// the server keeps for it, a cash tender with the cash handed over (#4971), and the change given back. A tender that was
// refused, or that waits for its reconciliation, is not printed; a receipt without tenders prints as before. It names
// who made the sale, under the date and the customer, on the roll, in the document data and in the shared text.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/counter_book.dart' show CounterBookTender;
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_report_data.dart';
import 'package:deskilo/features/money/presentation/counter_receipt_view.dart';
import 'package:deskilo/features/money/presentation/till_web_print.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _en = AppLocalizationsEn();
const _format = AppFormat(locale: 'en', currencyCode: 'EUR');

const _frozen = <String, Object?>{
  'version': 1,
  'number': 'R-00001',
  'currency': 'EUR',
  'price_basis': 'gross',
  'issued_at': '2026-12-02T09:41:00Z',
  'lines': <Object?>[],
  'totals': {'net_minor': '0', 'tax_minor': '0', 'gross_minor': '0', 'currency': 'EUR'},
  'tax_breakdown': <Object?>[],
  'operation': {'country': 'FR', 'operation': 'issue_receipt', 'regime': 'none', 'adapter': 'counter_receipt_v1'},
};

CounterBookTender _t(int part, String kind, int amount, {String state = 'accepted', int? given, String? reconciliation}) =>
    CounterBookTender(
      id: 't$part',
      part: part,
      kind: kind,
      amountMinor: amount,
      state: state,
      reconciliation: reconciliation,
      cashGivenMinor: given,
      changeMinor: given == null ? null : given - amount,
    );

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('the reprint prints each accepted tender in order, the cash handed over and the change', () {
    final doc = CounterReceiptDocument.decode(_frozen, paid: [
      _t(2, 'card', 300),
      _t(1, 'cash', 210, given: 500),
      _t(3, 'card', 100, state: 'refused'),
      _t(4, 'card', 50, reconciliation: 'needed'),
    ]);
    final print = counterReceiptPrint(_en, _format, doc, business: 'Shop', copy: 1);
    expect([for (final t in print.tenders) '${t.label}=${t.amount}'], ['${_en.tillReceiptCash}=€5.00', 'Card=€3.00']);
    expect(print.changeLabel, _en.tillReceiptChange);
    expect(print.change, '€2.90');
  });

  test('the shared text says the same', () {
    final doc = CounterReceiptDocument.decode(_frozen, paid: [_t(1, 'cash', 210, given: 500)]);
    final text = counterReceiptText(_en, _format, doc);
    expect(text, contains(_en.tillReceiptPaidLine(_en.tillReceiptCash, '€5.00')));
    expect(text, contains(_en.tillReceiptChangeLine('€2.90')));
  });

  test('a receipt without tenders, or paid exactly, prints no change', () {
    final none = counterReceiptPrint(_en, _format, CounterReceiptDocument.decode(_frozen), business: 'Shop', copy: 1);
    expect(none.tenders, isEmpty);
    expect(none.change, isEmpty);
    final exact = counterReceiptPrint(_en, _format, CounterReceiptDocument.decode(_frozen, paid: [_t(1, 'cash', 210, given: 210)]),
        business: 'Shop', copy: 1);
    expect(exact.change, isEmpty);
    expect(exact.changeLabel, isEmpty);
  });

  test('the receipt names who made the sale under the customer, and nothing where it is not known', () {
    final doc = CounterReceiptDocument.decode(_frozen, sellerId: 'm-ana');
    expect(doc.sellerId, 'm-ana');
    final named = counterReceiptPrint(_en, _format, doc, business: 'Shop', copy: 1, people: (customer: 'Ada', seller: 'Ana'));
    expect(named.seller, _en.tillReceiptSeller('Ana'));
    final roll = String.fromCharCodes(encodeReceipt(named, const EscposProfile()));
    expect(roll.indexOf('Ada'), lessThan(roll.indexOf('Ana')));
    expect(tillReportData(named)['receipt_seller'], _en.tillReceiptSeller('Ana'));
    expect(counterReceiptText(_en, _format, doc, seller: 'Ana'), contains(_en.tillReceiptSeller('Ana')));
    final unnamed = counterReceiptPrint(_en, _format, CounterReceiptDocument.decode(_frozen), business: 'Shop', copy: 1);
    expect(unnamed.seller, isEmpty);
    expect(String.fromCharCodes(encodeReceipt(unnamed, const EscposProfile())), isNot(contains('Served by')));
  });

  test('the Demo keeps the cash handed over with the sale and hands it to the receipt', () async {
    final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
    const ws = 'demo';
    final draft = await till.draft(ws, requestId: 'req-1', lines: const [TillLine(itemId: 'demo-item-milk', name: 'Oat milk', quantity: '1', unit: 'l')]);
    final sold = await till.finalize(ws, requestId: 'req-2', receiptId: draft.receiptId, expectedRevision: draft.revision,
        tenders: [TillTender(kind: 'cash', amountMinor: draft.totals.grossMinor, cashGivenMinor: draft.totals.grossMinor + 290)]);
    final doc = await till.receipt(ws, sold.receiptId);
    expect(doc.paid.single.cashGivenMinor, draft.totals.grossMinor + 290);
    expect(doc.paid.single.changeMinor, 290);
  });
}
