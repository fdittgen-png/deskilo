// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4583 -- the receipt names the customer a counter sale was made to: printed under the date on the roll and in the
// receipt's document data, as the sale is printed (with the customer's note) and as a copy is reprinted from the frozen
// receipt, which names the member as its financial subject. A sale to nobody named prints as before.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_report_data.dart';
import 'package:deskilo/features/money/presentation/till_receipt.dart';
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

const _totals = TillTotals(
  netMinor: 350,
  taxMinor: 70,
  grossMinor: 420,
  currency: 'EUR',
);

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

  test('a sale as printed names its customer and prints its note', () {
    ReceiptPrint of({String customer = ''}) => tillReceiptOf(
      l10n: _en,
      fmt: _format,
      sale: (
        business: 'Shop',
        sold: const TillSold(
          receiptId: 'r-1',
          number: 'R-00001',
          totals: _totals,
        ),
        draft: const TillDraft(
          receiptId: 'r-1',
          revision: 1,
          totals: _totals,
          lines: [
            TillPricedLine(label: 'Oat milk', grossMinor: 420, quantity: '1'),
          ],
          issueReceipt: 'supported',
          note: 'Gift wrap',
        ),
        lines: const [
          TillLine(itemId: 'milk', name: 'Oat milk', quantity: '1', unit: 'l'),
        ],
        at: DateTime(2026, 12, 2, 9, 41),
        givenMinor: 420,
        changeMinor: 0,
      ),
      copy: null,
      customer: customer,
    );
    final named = of(customer: 'Ada Lovelace');
    expect(named.customer, _en.tillReceiptCustomer('Ada Lovelace'));
    expect(named.note, 'Gift wrap');
    expect(of().customer, isEmpty);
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
    final copy = counterReceiptPrint(
      _en,
      _format,
      CounterReceiptDocument.decode(frozen('m-ada')),
      business: 'Shop',
      copy: 1,
      people: (customer: 'Ada Lovelace', seller: ''),
    );
    expect(copy.customer, _en.tillReceiptCustomer('Ada Lovelace'));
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
