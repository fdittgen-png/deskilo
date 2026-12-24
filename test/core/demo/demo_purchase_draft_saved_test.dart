// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person saves in the Demo reads as the server keeps it: a document that names no currency is in the
// business's own, and a bill shows its supplier. A bill without a currency would be compared with no order.
import 'package:deskilo/core/demo/seed/demo_purchase_seed.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/money/purchase_bill_form_kit.dart';

const _ws = 'ws-1';

void main() {
  late DemoPurchasing demo;
  setUp(() => demo = seedDemoPurchasing(DateTime(2026, 5, 13)));

  /// The document [draft] becomes once saved.
  Future<PurchaseDetail> saved(PurchaseDraft draft) async =>
      demo.purchases.fetchDetail(_ws, await demo.purchases.saveDraft(_ws, 'request', draft));

  test('a bill that names no currency is in the one of the business, and shows its supplier', () async {
    final supplier = demo.suppliers.suppliers.first;
    final bill = await saved(oneLineBill(grossCents: 6480, supplierId: supplier.id, reference: 'F-77'));
    expect((bill.summary.currency, bill.supplierName), ('EUR', supplier.name));
  });

  test('a bill in another currency keeps it', () async {
    final bill = await saved(oneLineBill(grossCents: 6480, reference: 'F-78', currency: 'USD'));
    expect((bill.summary.currency, bill.supplierName), ('USD', null));
  });

  test('a receipt a member paid is in the currency of the business', () async {
    final receipt = await saved(const PurchaseReceiptDraft(category: 'Tools', lines: [PurchaseLineDraft(grossCents: 900)]));
    expect(receipt.summary.currency, 'EUR');
  });
}
