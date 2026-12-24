// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business that charges no VAT deducts none: a bill with VAT printed on it asks for nothing, on its page and in the list.
import 'package:deskilo/features/money/presentation/widgets/purchase_document_list.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_status_chips.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_tax_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_tax_kit.dart';
import 'supplier_bill_vat_fixture.dart';

void main() {
  /// The old bill of 120.00 with 20.00 VAT nobody stated, as its page and the list show it.
  Future<void> show(WidgetTester tester, {required bool chargesVat, required bool mayState}) {
    final bill = supplierBill('B', DateTime(2026, 5, 4), [billLine(12000, 2000, null, null)]);
    final purchases = purchasesWithoutDocument()..held.add(bill);
    return pumpPurchaseTax(
      tester,
      Column(
        children: [
          PurchaseStatusChips(workspaceId: 'ws-1', detail: bill),
          PurchaseDocumentList(workspaceId: 'ws-1', purchases: [bill.listed], onOpen: (_) {}),
        ],
      ),
      overrides: purchaseTaxOverrides(purchases, purchases.taxes, mayState: mayState, chargesVat: chargesVat),
    );
  }

  for (final (who, mayState) in const [('who may state it', true), ('everybody else', false)]) {
    final key = ValueKey(mayState ? 'purchase-tax-state-B' : 'purchase-tax-missing-B');

    testWidgets('without VAT nothing is asked of $who', (tester) async {
      await show(tester, chargesVat: false, mayState: mayState);
      expect(find.byKey(key), findsNothing);
      expect(find.byKey(const ValueKey('purchase-chip-qualification')), findsNothing);
      expect(find.byKey(const ValueKey('purchase-chip-settlement')), findsOneWidget);
      expect(find.byKey(const ValueKey('purchase-B')), findsOneWidget);
    });

    testWidgets('with VAT the page and the list ask $who', (tester) async {
      await show(tester, chargesVat: true, mayState: mayState);
      expect(find.byKey(key), findsNWidgets(2));
      expect(find.byType(PurchaseTaxButton), findsNWidgets(2));
    });
  }
}
