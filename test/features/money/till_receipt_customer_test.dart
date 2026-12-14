// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4583 -- the receipt names the customer a counter sale was made to: printed under the date on the roll and in the
// receipt's document data, as the sale is first printed (with the customer's note) and as a copy is reprinted, both from
// the frozen receipt, which names the member as its financial subject (B6). A sale to nobody named prints as before.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_report_data.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/presentation/till_web_print.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _en = AppLocalizationsEn();
const _format = AppFormat(locale: 'en', currencyCode: 'EUR');

ReceiptPrint _print({String customer = ''}) => ReceiptPrint(
  business: 'Shop',
  title: 'Receipt R-00001',
  issuedAt: '2026-12-02 09:41',
  lines: const [ReceiptPrintLine(label: 'Oat milk', amount: '4.20')],
  taxLabel: 'of which tax',
  tax: '0.70',
  totalLabel: 'TOTAL',
  total: '4.20',
  tenders: const [],
  footer: 'Thank you',
  customer: customer,
);

String _roll(ReceiptPrint p) =>
    String.fromCharCodes(encodeReceipt(p, const EscposProfile()));

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('the roll and the document data name the customer under the date, and nothing for nobody', () {
    final roll = _roll(_print(customer: 'Customer: Ada Lovelace'));
    expect(roll.indexOf('2026-12-02'), lessThan(roll.indexOf('Ada Lovelace')));
    expect(roll.indexOf('Ada Lovelace'), lessThan(roll.indexOf('Oat milk')));
    expect(
      encodeReceipt(_print(), const EscposProfile()),
      encodeReceipt(_print(), const EscposProfile()),
    );
    expect(_roll(_print()), isNot(contains('Customer')));
    expect(
      tillReportData(
        _print(customer: 'Customer: Ada Lovelace'),
      )['receipt_customer'],
      'Customer: Ada Lovelace',
    );
    expect(tillReportData(_print())['receipt_customer'], '');
  });

  test('a copy reprinted from the frozen receipt reads its customer, and names the member it is given', () {
    Map<String, Object?> frozen(Object? subject) => {
      'version': 1,
      'number': 'R-00001',
      'currency': 'EUR',
      'price_basis': 'gross',
      'issued_at': '2026-12-02T09:41:00Z',
      'lines': const <Object?>[],
      'totals': {
        'net_minor': '0',
        'tax_minor': '0',
        'gross_minor': '0',
        'currency': 'EUR',
      },
      'tax_breakdown': const <Object?>[],
      'financial_subject_id': subject,
      'operation': {
        'country': 'FR',
        'operation': 'issue_receipt',
        'regime': 'none',
        'adapter': 'counter_receipt_v1',
      },
    };
    expect(CounterReceiptDocument.decode(frozen('m-ada')).customerId, 'm-ada');
    expect(CounterReceiptDocument.decode(frozen(null)).customerId, isNull);
    for (final n in [null, 1]) {
      // the first print (null) and a copy: one builder, from the frozen receipt (B6)
      final print = counterReceiptPrint(
        _en,
        _format,
        CounterReceiptDocument.decode(frozen('m-ada'), note: 'Gift wrap'),
        business: 'Shop',
        copy: n,
        people: (customer: 'Ada Lovelace', seller: ''),
      );
      expect(print.customer, _en.tillReceiptCustomer('Ada Lovelace'));
      expect(print.note, 'Gift wrap');
      expect(print.copyMark, n == null ? isEmpty : _en.tillReceiptCopy('1'));
    }
    expect(
      counterReceiptPrint(
        _en,
        _format,
        CounterReceiptDocument.decode(frozen(null)),
        business: 'Shop',
        copy: 1,
      ).customer,
      isEmpty,
    );
  });

  test(
    'the Demo freezes the customer the sale was made to, as the server does',
    () async {
      final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
      final s = TillSession(port: till, workspaceId: 'ws-1');
      addTearDown(s.dispose);
      await s.setCustomer(
        const TillCustomer(id: 'm-ada', name: 'Ada Lovelace'),
      );
      await s.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l');
      await s.payCash(s.state.value.draft!.totals.grossMinor);
      final receipt = await till.receipt('ws-1', s.state.value.sold!.receiptId);
      expect(receipt.customerId, 'm-ada');
    },
  );
}
