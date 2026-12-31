// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of an order line with the VAT in it: what the line and the order come to, what a request and an answer say, and the bill
// that agrees with it.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/domain/purchase_line.dart' show PurchasePurpose;
import 'package:deskilo/features/money/domain/purchase_line_amounts.dart';
import 'package:deskilo/features/money/domain/purchase_line_match.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_report.dart';
import 'package:deskilo/features/money/presentation/orders/counterpart_change_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../parity/rounding_cases.dart';

/// An order line as the server answers it, with [more] in place of its own.
Map<String, Object?> _line([Map<String, Object?> more = const {}]) => {
  'line_no': 1,
  'description': 'Chairs',
  'quantity': 2,
  'unit_price_cents': 17000,
  'vat_rate_percent': 20,
  'received_quantity': 2,
  ...more,
};

/// An order of [lines].
PurchaseOrder _order(List<Map<String, Object?>> lines) => PurchaseOrder.fromJson({
  'id': 'o1',
  'reference': '2026-0001',
  'supplier_id': 's1',
  'supplier_name': 'Metro',
  'state': 'partly_received',
  'currency': 'EUR',
  'revision': 2,
  'lines': lines,
});

const _gross = {'price_gross': true};

/// A shared line of two chairs at [cents] before VAT and, where given, [withVat].
CounterpartLine _shared(int cents, [int? withVat]) => CounterpartLine.fromJson({
  'id': '1',
  'description': 'Chairs',
  'quantity': '2',
  'unit_price_cents': cents,
  if (withVat != null) 'price_with_vat': {'cents': withVat, 'percent': '20'},
});

void main() {
  test('a line comes to what the shared rounding cases say, before VAT and with it', () {
    var seen = 0;
    for (final c in roundingRows('lines')) {
      final minor = c['base_quantity'] == '1' ? amountMinor(c['currency']! as String, c['unit_price']! as String) : null;
      if (minor == null) continue; // a price of several, or of a part of a cent, is none an order line can have
      seen++;
      final got = purchaseLineAmounts(
        quantity: ExactQuantity.parse(c['quantity']! as String),
        unitPriceCents: minor,
        percent: double.parse(c['percent']! as String),
        priceGross: c['basis'] == 'gross',
      );
      expect(got, (netCents: c['net'], grossCents: c['gross']), reason: '${c['id']}: ${c['why']}');
    }
    expect(seen, greaterThan(3));
  });

  test('two at 170.00 with VAT in the price are 340.00, of which 283.33 before VAT', () {
    final order = _order([_line(_gross)]);
    expect((order.netCents, order.vatCents, order.totalCents), (28333, 5667, 34000));
    expect(_order([_line()]).totalCents, 40800, reason: 'a price that says nothing is one before VAT');
  });

  test('a line comes to what the server says it does', () {
    final order = _order([_line({..._gross, 'net_cents': 28334, 'gross_cents': 34001})]);
    expect((order.netCents, order.totalCents), (28334, 34001));
  });

  test('the request says the choice only where it was made', () {
    PurchaseOrderLineDraft draft({required bool? gross}) =>
        PurchaseOrderLineDraft(description: 'Chairs', quantity: 2, unitPriceCents: 17000, priceGross: gross, vatRatePercent: 20, vatRateId: 'r-20');
    const before = {'description': 'Chairs', 'quantity': 2.0, 'unit': '', 'unit_price_cents': 17000, 'vat_rate_id': 'r-20'};
    expect(draft(gross: null).toJson(), before);
    expect(draft(gross: true).toJson(), {...before, 'price_gross': true});
    expect(draft(gross: false).toJson(), {...before, 'price_gross': false});
    expect((draft(gross: true).netCents, draft(gross: true).vatCents), (28333, 5667));
  });

  group('the bill of an order with VAT in its prices', () {
    MatchBillLine billed(int net, int gross) =>
        MatchBillLine(quantity: ExactQuantity.parse('2'), description: 'Chairs', netCents: net, grossCents: gross);
    LineComparison compared(PurchaseOrder order, MatchBillLine line) =>
        compareBill(of: OrderBills(order: order, receipts: const [], bills: const []), billCurrency: 'EUR', proposed: [line]).lines.single;

    test('starts with 340.00', () {
      final line = billLinesOf(
        OrderBills(order: _order([_line(_gross)]), receipts: const [], bills: const []),
        useOf: (_) => (purpose: PurchasePurpose.operating, isService: false, deductiblePct: 100),
      ).single;
      expect((line.grossCents, line.taxCents), (34000, 5667));
    });

    test('agrees at 340.00, however its tax was rounded', () {
      final order = _order([_line(_gross)]);
      for (final net in [28333, 28334]) {
        final c = compared(order, billed(net, 34000));
        expect((c.matches, c.priceDifferenceCents), (true, 0), reason: 'a bill of $net before VAT');
      }
      expect(compared(order, billed(28334, 34001)).matches, isFalse);
    });

    test('is another one at 340.00 with another rate of VAT', () {
      final c = compared(_order([_line(_gross)]), billed(34000, 34000));
      expect((c.matches, c.priceDifferenceCents), (false, 5667));
    });

    test('is held to the amount before VAT where one price that arrived is one before VAT', () {
      final order = _order([_line(_gross), _line({'line_no': 2, 'description': 'Tables'})]);
      expect(compared(order, billed(28334, 34000)).exposureCents, 1);
    });
  });

  test('the paper says of each price whether the VAT is in it', () {
    List<Object?> prices(List<Map<String, Object?>> lines) => [
      for (final l
          in purchaseOrderReportData(
                _order(lines),
                supplier: null,
                format: (
                  money: (m) => '$m',
                  date: (d) => '$d',
                  quantity: (q) => '$q',
                  priced: (a, {required gross}) => gross ? '$a with' : '$a before',
                ),
                issued: (on: DateTime(2026, 12, 30), by: 'Bar', chargesVat: true),
              )['lines']!
              as List)
        (l as Map)['unit_price'],
    ];
    expect(prices([_line(_gross), _line({'line_no': 2})]), ['17000 with', '17000 before']);
    expect(prices([_line()]), ['17000'], reason: 'an order without such a price is written as it was');
  });

  test('a shared line with VAT in its price comes to the amount of the order, and is the same price by the rule of the server', () {
    final line = _shared(14167, 17000);
    expect(line.netCents, 28333);
    expect(line.samePrice(_shared(14167)), isTrue, reason: '283.34 and 283.33: the cent of one rounding');
    expect(line.samePrice(_shared(14167, 17001)), isFalse);
    CounterpartTerms terms(CounterpartLine l) => CounterpartTerms(reference: '', currency: 'EUR', netCents: l.netCents, lines: [l]);
    expect(counterpartDifference(terms(line), terms(_shared(14167))).changed, isEmpty);
    expect(counterpartDifference(terms(line), terms(_shared(15000, 18000))).changed, ['1']);
    final (was, now) = (terms(line), terms(_shared(15000, 18000)));
    final words = counterpartTermsWords(
      AppLocalizationsEn(),
      const AppFormat(locale: 'en_GB', currencyCode: 'EUR'),
      was,
      now,
      counterpartDifference(was, now),
    ).join(' ');
    expect(words, allOf(contains('180.00 incl. VAT'), contains('170.00 incl. VAT')), reason: 'the change shows the price as it was typed');
  });
}
