// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo takes a price with VAT in it on an order line as the server does: the same sums, the same refusal, the same comparison of a
// bill, and the same price at the linked business.
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/demo/seed/demo_counterpart_documents.dart';
import 'package:deskilo/features/money/application/purchase_order_refused.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_refusal.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:flutter_test/flutter_test.dart';

/// The purchase orders of a Demo business with one supplier.
Future<({FakePurchaseOrderRepository orders, String supplier})> _book() async {
  final suppliers = FakeSupplierRepository();
  await suppliers.save('ws', const SupplierDraft(name: 'Metro', countryCode: 'FR'));
  final orders = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => DateTime(2026, 12, 30));
  return (orders: orders, supplier: suppliers.suppliers.single.id);
}

/// Two chairs at 170.00.
PurchaseOrderLineDraft _chairs({required bool? gross, double? percent = 20, int cents = 17000}) =>
    PurchaseOrderLineDraft(description: 'Chairs', quantity: 2, unitPriceCents: cents, priceGross: gross, vatRatePercent: percent);

void main() {
  test('an order of two at 170.00 with VAT is 340.00, and one saved by an app that says nothing keeps the choice', () async {
    final (:orders, :supplier) = await _book();
    final saved = await orders.save('ws', 'r1', PurchaseOrderDraft(supplierId: supplier, lines: [_chairs(gross: true)]));
    expect((saved.netCents, saved.totalCents), (28333, 34000));
    Future<PurchaseOrder> again(String request, PurchaseOrder was, PurchaseOrderLineDraft line) => orders.save(
      'ws',
      request,
      PurchaseOrderDraft(orderId: was.id, expectedRevision: was.revision, supplierId: supplier, lines: [line]),
    );
    final same = await again('r2', saved, _chairs(gross: null));
    expect(same.totalCents, 34000);
    final other = await again('r3', same, _chairs(gross: null, cents: 18000));
    expect((other.lines.single.priceGross, other.netCents), (false, 36000));
  });

  test('a price with VAT is refused on a line without a rate, at its field', () async {
    final (:orders, :supplier) = await _book();
    try {
      await orders.save('ws', 'r1', PurchaseOrderDraft(supplierId: supplier, lines: [_chairs(gross: true, percent: null)]));
      fail('the line was taken');
    } on Object catch (e) {
      final refused = purchaseOrderRefusedOf(e);
      expect((refused?.field, refused?.line), (PurchaseOrderRefusedField.priceGross, 0));
    }
  });

  test('the linked business reads the price before VAT and the one with it, and sells at the one with it', () async {
    final (:orders, :supplier) = await _book();
    final saved = await orders.save('ws', 'r1', PurchaseOrderDraft(supplierId: supplier, lines: [_chairs(gross: true)]));
    final terms = demoPurchaseTerms(saved);
    final line = terms.lines.single;
    expect((line.unitPriceCents, line.priceWithVat, terms.netCents), (14167, (cents: 17000, percent: 20.0), 28333));
    final sold = demoLineToSell(line);
    expect((sold.unitPrice, sold.grossPrice), ('170.00', true));
    expect(demoSoldLines([sold]).single.samePrice(line), isTrue);
    final odd = demoPurchaseTerms(
      await orders.save('ws', 'r2', PurchaseOrderDraft(supplierId: supplier, lines: [_chairs(gross: true, percent: 5.5)])),
    ).lines.single;
    expect((demoLineToSell(odd).unitPrice, demoLineToSell(odd).grossPrice), ('161.14', false), reason: 'the seller has another rate');
  });
}
