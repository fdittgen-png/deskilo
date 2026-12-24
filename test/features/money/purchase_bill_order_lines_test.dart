// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of an order on a supplier's bill: which entries stay when another order is picked, and that a save waits for them.
import 'dart:async';

import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/features/money/domain/purchase_line_match.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_bill_lines.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';

void main() {
  test('an item or a printed VAT a person entered counts as an entry, one the form filled does not', () {
    final picked = BillLineEntry()..item.value = (itemId: 'beans', quantity: '2', unit: 'kg');
    final printed = BillLineEntry()..tax.text = '4.01';
    final order = billOrder('o-1', [1000]).lines.single;
    final copied = BillLineEntry(orderLine: order)
      ..fill(billLinesOf(
        OrderBills(order: billOrder('o-1', [1000]), receipts: const [], bills: const []),
        useOf: (_) => (purpose: .operating, isService: false, deductiblePct: 100),
      ).single);
    expect((picked.isTouched, printed.isTouched, copied.isTouched), (true, true, false));
  });

  test('a line that stays when another order is picked charges no line of an order', () {
    final first = billOrder('o-1', [1000]).lines.single;
    final second = billOrder('o-2', [7000]).lines.single;
    final kept = BillLineEntry(orderLine: first)..description.text = 'typed';
    final lines = BillLines()..replaceUntouched([kept]);
    final copy = BillLineEntry(orderLine: second);
    lines.replaceUntouched([copy]);
    expect(lines.all, [kept, copy]);
    expect(kept.orderLine, isNull);
    expect(lines.charging(second), same(copy));
  });

  testWidgets('a save waits for the lines of the order, whatever is chosen meanwhile', (tester) async {
    final order = billOrder('o-1', [1000, 3000], received: '2');
    final answer = Completer<OrderBills?>();
    final purchases = BillPurchases();
    await openNewBill(tester, purchases: purchases, orders: BillOrders([order], bills: (_) => answer.future));
    await typeBill(tester, 'purchase-gross', '12.00');
    await pickBill(tester, 'purchase-order-link', 'o-1');
    await pickBill(tester, 'purchase-purpose', 'Long-lasting');
    await tapBill(tester, 'purchase-save', settle: false);
    expect(purchases.sent, isEmpty);
    expect(billField('purchase-save-working'), findsOneWidget);
    expect(tester.widget<FilledButton>(billField('purchase-save')).onPressed, isNull);
    answer.complete(OrderBills(order: order, receipts: const [], bills: const []));
    await tester.pumpAndSettle();
    expect(purchases.sent.single.lines.first.description, isEmpty);
    expect(billField('purchase-save'), findsNothing);
  });

  testWidgets('each line of an order is copied, and the accepted quantity goes to the line it belongs to', (tester) async {
    final order = billOrder('o-1', [2500, 1000, 3000], received: '2', ofItems: true);
    final purchases = BillPurchases();
    await openNewBill(
      tester,
      purchases: purchases,
      orders: BillOrders([order], bills: (_) async => OrderBills(order: order, receipts: const [], bills: const [])),
      features: const {purchaseOrdersKey, purchaseAnalyticsKey},
      overrides: [
        servicesProvider.overrideWith((ref) async => [
          for (final id in ['item-1', 'item-2', 'item-3']) ServiceItem(id: id, workspaceId: 'ws', name: 'Goods $id', priceCents: 0, active: true),
        ]),
      ],
    );
    await pickBill(tester, 'purchase-order-link', 'o-1');
    await tester.pumpAndSettle();
    await tapBill(tester, 'purchase-line-more-1');
    await typeBill(tester, 'purchase-quantity-1', '5');
    await typeBill(tester, 'purchase-gross-1', '60.00');
    await tapBill(tester, 'purchase-match-take-2');
    await tapBill(tester, 'purchase-save');
    expect(
      [for (final l in purchases.sent.single.lines) (l.item?.serviceId, l.chargedQuantity, l.grossCents, l.taxCents)],
      [('item-1', 2.0, 6000, 1000), ('item-2', 2.0, 2400, 400), ('item-3', 2.0, 7200, 1200)],
    );
  });

  testWidgets('a typed line stays beside those of the order, and the form says so', (tester) async {
    final purchases = BillPurchases();
    await openNewBill(tester, purchases: purchases, orders: BillOrders([billOrder('o-1', [1000, 3000])]));
    await typeBill(tester, 'purchase-gross', '12.00');
    expect(billField('purchase-lines-kept'), findsNothing);
    await pickBill(tester, 'purchase-order-link', 'o-1');
    await tester.pumpAndSettle();
    expect(billField('purchase-lines-kept'), findsOneWidget);
    await tapBill(tester, 'purchase-save');
    expect([for (final l in purchases.sent.single.lines) l.grossCents], [1200, 2400, 7200]);
  });

  testWidgets('where the earlier bills of an order cannot be read no amount is proposed', (tester) async {
    final order = billOrder('o-1', [1000, 3000], received: '2');
    final purchases = BillPurchases();
    final orders = BillOrders([order], bills: (_) async => throw StateError('unread'));
    await openNewBill(tester, purchases: purchases, orders: orders);
    await pickBill(tester, 'purchase-order-link', 'o-1');
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(find.descendant(of: billField('purchase-gross'), matching: find.byType(EditableText))).controller.text, isEmpty);
    expect(billField('purchase-gross-1'), findsNothing);
    await tapBill(tester, 'purchase-save');
    expect(purchases.sent, isEmpty);
    expect(billField('purchase-problem-gross'), findsOneWidget);
    await typeBill(tester, 'purchase-gross', '96.00');
    await tapBill(tester, 'purchase-save');
    expect((purchases.sent.single.supplierId, purchases.sent.single.grossCents, orders.links.single.$2), ('s-1', 9600, 'o-1'));
  });
}
