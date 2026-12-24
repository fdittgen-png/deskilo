// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of an order on a supplier's bill: which entries stay when another order is picked, and that a save waits for them.
import 'dart:async';

import 'package:deskilo/features/money/domain/purchase_line_match.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_bill_lines.dart';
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
}
