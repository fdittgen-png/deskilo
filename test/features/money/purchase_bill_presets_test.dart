// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a line of a supplier's bill starts at: the VAT rate of the first that answers, the share and the purpose; what a line
// comes to; and the due day until it is typed over.
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/domain/payment_term_profile.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_bill_amounts.dart';
import 'package:deskilo/features/money/domain/purchase_bill_due.dart';
import 'package:deskilo/features/money/domain/purchase_bill_presets.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_proposals.dart';
import 'package:deskilo/features/money/domain/supplier_billed.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter_test/flutter_test.dart';

const _rates = [
  VatRate(id: 'std', label: 'Standard', percent: 20, isDefault: true),
  VatRate(id: 'food', label: 'Food', percent: 5.5),
];

const _car = ExpenseCategory(
  id: 'c', code: 'c_car', label: 'Car', sortOrder: 10, builtIn: false, retired: false, vatRatePercent: 10, deductiblePercent: 80,
);

/// The bills of a supplier, the newest first, each of the lines (purpose, percent, deductible share of 100.00 tax).
SupplierBilled _billed(List<List<(PurchasePurpose, double, int)>> bills) => SupplierBilled([
  for (final (i, lines) in bills.indexed)
    (
      day: DateTime(2026, 12, 22 - i),
      currency: 'EUR',
      lines: [
        for (final (n, (purpose, percent, share)) in lines.indexed)
          PurchaseLine(
            lineNo: n + 1,
            description: 'x',
            grossCents: 60000,
            taxCents: percent == 0 ? 0 : 10000,
            taxRatePercent: percent,
            recoverableTaxCents: percent == 0 ? 0 : share * 100,
            recognitionKind: purpose.wire,
          ),
      ],
    ),
]);

PurchaseOrderLine _ordered(double? percent) =>
    PurchaseOrderLine(lineNo: 1, description: 'x', quantity: 1, unitPriceCents: 100, vatRatePercent: percent);

/// The preset as (who, percent, share).
(BillVatSource, double?, double) _vat({
  bool charges = true,
  SupplierPlace place = SupplierPlace.home,
  SupplierBilled billed = SupplierBilled.none,
  PurchaseOrderLine? order,
  ItemVatRates? item,
  ExpenseCategory? category,
}) {
  final p = proposeBillVat(
    setting: (businessChargesVat: charges, place: place, rates: _rates),
    purpose: PurchasePurpose.operating,
    billed: billed,
    orderLine: order,
    item: item,
    category: category,
  );
  return (p.source, p.percent, p.deductiblePct);
}

void main() {
  const use = PurchasePurpose.operating;
  const food = (groupRateId: 'food', ownRateId: '');
  final before = _billed([[(use, 8.5, 50)]]);

  test('the first that answers says the rate: order, item, last bill, category, standard', () {
    expect(_vat(order: _ordered(2.1), item: food, billed: before, category: _car), (BillVatSource.order, 2.1, 50.0));
    expect(_vat(item: food, billed: before, category: _car), (BillVatSource.item, 5.5, 50.0));
    expect(_vat(billed: before, category: _car), (BillVatSource.lastBill, 8.5, 50.0));
    expect(_vat(category: _car), (BillVatSource.category, 10.0, 80.0));
    expect(_vat(), (BillVatSource.standard, 20.0, 100.0));
  });

  test('a supplier whose last bill had no VAT starts at "No VAT", before its item and the category', () {
    final none = _billed([[(use, 0, 0)], [(use, 20, 100)]]);
    expect(_vat(billed: none, item: food, category: _car), (BillVatSource.supplierWithoutVat, 0.0, 80.0));
    expect(_vat(billed: none, order: _ordered(20)).$1, BillVatSource.order);
    final unstated = SupplierBilled([
      (day: DateTime(2026), currency: 'EUR', lines: const [PurchaseLine(lineNo: 1, description: 'x', grossCents: 100, recognitionKind: 'operating')]),
    ]);
    expect(_vat(billed: unstated).$1, BillVatSource.standard, reason: 'a bill that never said its tax is no "No VAT"');
  });

  test('an order without a rate was saved as "No VAT"', () {
    expect(_vat(order: _ordered(null)), (BillVatSource.order, 0.0, 100.0));
  });

  test('the last bill answers for the same purpose only, and not where it has two rates for it', () {
    expect(_vat(billed: _billed([[(PurchasePurpose.asset, 10, 50)]])).$1, BillVatSource.standard);
    expect(_vat(billed: _billed([[(PurchasePurpose.asset, 10, 50)], [(use, 5.5, 100)]])), (BillVatSource.lastBill, 5.5, 100.0));
    expect(_vat(billed: _billed([[(use, 5.5, 100), (use, 20, 100)]])).$1, BillVatSource.standard);
  });

  test('a business not subject to VAT gets no rate', () {
    expect(_vat(charges: false, order: _ordered(20), category: _car), (BillVatSource.businessWithoutVat, null, 100.0));
  });

  test('a supplier abroad gets nothing from the item, the category or the business: a person decides', () {
    expect(_vat(place: SupplierPlace.abroad, item: food, category: _car), (BillVatSource.nobody, null, 80.0));
    expect(_vat(place: SupplierPlace.abroad, billed: before).$1, BillVatSource.lastBill, reason: 'what a person decided for it before');
  });

  test('the purpose is resale for goods the business sells, else the last answer, else day-to-day use', () {
    expect(proposeBillPurpose(itemIsForResale: true, billed: before).purpose, PurchasePurpose.stock);
    expect(proposeBillPurpose(itemIsForResale: false), (purpose: use, isService: false));
    expect(proposeBillPurpose(itemIsForResale: false, billed: _billed([[(PurchasePurpose.stock, 20, 100)], [(PurchasePurpose.asset, 20, 100)]])).purpose, PurchasePurpose.asset);
    final service = SupplierBilled([
      (day: DateTime(2026), currency: 'EUR', lines: const [PurchaseLine(lineNo: 1, description: 'x', grossCents: 100, recognitionKind: 'operating', isService: true)]),
    ]);
    expect(proposeBillPurpose(itemIsForResale: false, billed: service), (purpose: use, isService: true));
  });

  test('a line comes to its net, its VAT and the part to deduct; the VAT moves by one cent at most', () {
    expect(billLineAmounts(grossCents: 266400, percent: 20, deductiblePct: 100), (netCents: 222000, taxCents: 44400, deductibleCents: 44400));
    expect(billLineAmounts(grossCents: 266400, percent: 20, deductiblePct: 50, taxCents: 44401), (netCents: 221999, taxCents: 44401, deductibleCents: 22201));
    expect(billLineAmounts(grossCents: 5000, percent: 0, deductiblePct: 100, taxCents: 7), (netCents: 5000, taxCents: 0, deductibleCents: 0));
    expect(billTaxFits(grossCents: 266400, percent: 20, taxCents: 44401), isTrue);
    expect(billTaxFits(grossCents: 266400, percent: 20, taxCents: 44402), isFalse);
  });

  test('the share of a stored line reads as it was typed and gives the same cents', () {
    for (final share in [0.0, 33.0, 50.0, 66.7, 80.0, 100.0]) {
      final cents = (44400 * share / 100).round();
      expect(deductibleShareOf(taxCents: 44400, deductibleCents: cents), share);
    }
    expect(deductibleShareOf(taxCents: 0, deductibleCents: 0), isNull);
    expect(deductibleShareOf(taxCents: 100, deductibleCents: null), isNull);
  });

  test('the due day follows the date after the supplier\'s term, else the business\'s, until one is typed', () {
    const net30 = PaymentTermProfile(id: 'd', code: 'net_30', dueDays: 30, isDefault: true);
    const net10 = PaymentTermProfile(id: 's', code: 'net_10', dueDays: 10);
    final day = DateTime(2026, 5, 4);
    expect(proposeBillDue(day, supplierProfileId: 's', supplierDays: 7, profiles: const [net30, net10]), DateTime(2026, 5, 14));
    expect(proposeBillDue(day, supplierDays: 7, profiles: const [net30]), DateTime(2026, 5, 11));
    expect(proposeBillDue(day, profiles: const [net10, net30]), DateTime(2026, 6, 3));
    expect(proposeBillDue(day, profiles: const [net10]), isNull);
    expect(proposeBillDue(null, supplierDays: 7), isNull);
    final due = const BillDue.proposed(null).follow(DateTime(2026, 6, 3)).follow(DateTime(2026, 6, 4));
    expect((due.day, due.isTyped), (DateTime(2026, 6, 4), false));
    expect(BillDue.typed(day).follow(DateTime(2026, 6, 4)).day, day);
    expect(const BillDue.typed(null).follow(day).day, day, reason: 'an emptied field is proposed again');
  });
}
