// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What comes after a delivery: the page of an order that arrived and has no bill leads to the supplier's bill of its lines.
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_receipt_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';

/// The orders of a business that holds [order] alone; the bill linked to it counts as its bill from then on.
BillOrders _ordersOf(PurchaseOrder order) {
  late final BillOrders orders;
  return orders = BillOrders(
    [order],
    bills: (_) async => OrderBills(
      order: order,
      receipts: const [],
      bills: [for (final (id, _) in orders.links) MatchBill(id: id, lines: const [])],
    ),
  );
}

void main() {
  const bill = 'purchase-order-bill-o-1';
  const receive = 'purchase-order-receive-o-1';

  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets("at ${size.width.toInt()} px an order that arrived whole leads to the supplier's bill of its lines", (tester) async {
      final order = billOrder('o-1', [2500, 1000, 3000], received: '2', state: PurchaseOrderState.received);
      final purchases = BillPurchases();
      final orders = _ordersOf(order);
      await pumpBill(
        tester,
        SingleChildScrollView(child: PurchaseOrderReceiptActions(order: order, workspaceId: 'ws', canWrite: true)),
        purchases: purchases,
        orders: orders,
        size: size,
      );
      expect(billField(receive), findsNothing, reason: 'nothing is left to arrive');
      expect(tester.widget(billField(bill)), isA<FilledButton>(), reason: 'the bill is what comes next');
      await tapBill(tester, bill);
      await tapBill(tester, 'purchase-save');
      final sent = purchases.sent.single;
      expect(sent.supplierId, 's-1');
      expect(
        [for (final l in sent.lines) (l.description, l.quantity, l.grossCents, l.taxCents)],
        [('o-1 line 1', 2.0, 6000, 1000), ('o-1 line 2', 2.0, 2400, 400), ('o-1 line 3', 2.0, 7200, 1200)],
      );
      expect(orders.links.single.$2, 'o-1');
      expect(billField(bill), findsNothing, reason: 'the order has its bill');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('while goods are still expected the delivery and the bill stand side by side, neither before the other', (tester) async {
    final order = billOrder('o-1', [2500], received: '1', state: PurchaseOrderState.partlyReceived);
    await pumpBill(
      tester,
      SingleChildScrollView(child: PurchaseOrderReceiptActions(order: order, workspaceId: 'ws', canWrite: true)),
      purchases: BillPurchases(),
      orders: _ordersOf(order),
    );
    expect(tester.widget(billField(receive)), isA<OutlinedButton>());
    expect(tester.widget(billField(bill)), isA<OutlinedButton>());
  });
}
