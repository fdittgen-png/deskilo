// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ways to a supplier's credit note: "Add purchase", the page of a held bill, and the order whose rejected goods were billed.
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/supplier_credit_note.dart';
import 'package:deskilo/features/money/presentation/widgets/add_purchase_button.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_receipt_actions.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';
import 'supplier_credit_note_kit.dart';

/// The page of the bill 'bill-1' over [purchases], for a person who holds the rights [held].
Future<void> pumpHeldBill(WidgetTester tester, NotePurchases purchases, {Size size = const Size(1440, 900), Set<String> held = const {}}) =>
    pumpBill(
      tester,
      PurchaseRecord(workspaceId: 'ws', purchaseId: 'bill-1', held: held),
      purchases: purchases,
      orders: noteOrders(),
      size: size,
    );

void main() {
  const fromBill = 'purchase-claim-credit-owed-bill-1';
  const fromOrder = 'purchase-order-credit-PO-2026-0002';
  const rule = CreditNoteRule(decides: false);

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} px a held bill leads to its credit note, all filled in but the number', (tester) async {
      final purchases = NotePurchases([noteBill('bill-1', rule: rule)]);
      await pumpHeldBill(tester, purchases, size: size, held: const {'managePurchases'});
      await tapBill(tester, fromBill);
      await typeBill(tester, 'credit-note-number', 'AV-77');
      await tapBill(tester, 'credit-note-save');
      expect((purchases.notes.single.billId, purchases.notes.single.grossCents), ('bill-1', 9759));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('who may record no credit note is not offered one', (tester) async {
    await pumpHeldBill(tester, NotePurchases([noteBill('bill-1')]), held: const {'managePurchases'});
    expect(billField('purchase-claim-owed-bill-1'), findsOneWidget);
    expect(billField(fromBill), findsNothing);
  });

  testWidgets('the order whose rejected goods were billed leads to the credit note of that bill', (tester) async {
    final purchases = NotePurchases([noteBill('bill-1', rule: rule)]);
    await pumpBill(
      tester,
      SingleChildScrollView(child: PurchaseOrderReceiptActions(order: noteOrder, workspaceId: 'ws', canWrite: true)),
      purchases: purchases,
      orders: noteOrders(),
    );
    await tapBill(tester, fromOrder);
    expect(find.text('For bill F-bill-1'), findsOneWidget);
    expect(find.textContaining('97.59'), findsWidgets);
  });

  testWidgets('an order whose rejected goods were not billed offers none', (tester) async {
    await pumpBill(
      tester,
      SingleChildScrollView(child: PurchaseOrderReceiptActions(order: noteOrder, workspaceId: 'ws', canWrite: true)),
      purchases: NotePurchases(const []),
      orders: BillOrders([noteOrder]),
    );
    expect(billField(fromOrder), findsNothing);
  });

  testWidgets('Add purchase offers the credit note of a supplier', (tester) async {
    await pumpBill(
      tester,
      Builder(builder: (context) => AddPurchaseButton(currency: appFormatOf(context).moneyIn('EUR'), workspaceId: 'ws', bills: true)),
      purchases: NotePurchases([noteBill('bill-1', rule: rule)]),
      orders: noteOrders(),
    );
    await tapBill(tester, 'add-purchase');
    await tapBill(tester, 'add-purchase-credit');
    expect(billField('credit-note-supplier'), findsOneWidget);
  });
}
