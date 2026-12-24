// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What comes after a delivery: the page of an order that arrived and has no bill leads to the supplier's bill of its lines.
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_receipt_actions.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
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

  /// The page's part below the lines of an order that arrived whole and has [bills]; [rights] are the rights of the person.
  Future<void> show(
    WidgetTester tester,
    Future<OrderBills?> Function(PurchaseOrder order) bills, {
    bool canWrite = true,
    Set<WorkspacePermission> rights = const {},
  }) async {
    final order = billOrder('o-1', [2500], received: '2', state: PurchaseOrderState.received);
    await pumpBill(
      tester,
      SingleChildScrollView(child: PurchaseOrderReceiptActions(order: order, workspaceId: 'ws', canWrite: canWrite)),
      purchases: BillPurchases(),
      orders: BillOrders([order], bills: (_) => bills(order)),
      size: const Size(390, 844),
      scale: 2,
      overrides: [myPermissionsProvider.overrideWithValue(rights)],
    );
    expect(tester.takeException(), isNull);
  }

  /// The bills [bills] of an order, as the page reads them.
  Future<OrderBills?> Function(PurchaseOrder order) holding(List<MatchBill> bills) =>
      (order) async => OrderBills(order: order, receipts: const [], bills: bills);

  /// The line that names the document [id], and the texts on it.
  Finder named(String id) => billField('purchase-order-bill-open-$id');
  List<String?> texts(WidgetTester tester, String id) => [
    for (final t in tester.widgetList<Text>(find.descendant(of: named(id), matching: find.byType(Text)))) t.data,
  ];

  const first = MatchBill(id: 'b-1', reference: 'R-77', stateWire: 'approved', approved: true, grossCents: 6000, currency: 'EUR', lines: []);
  const second = MatchBill(id: 'b-2', stateWire: 'pending', pending: true, grossCents: 1250, currency: 'EUR', lines: []);
  const credit = MatchBill(id: 'c-1', reference: 'CN-3', stateWire: 'approved', approved: true, credit: true, grossCents: 500, currency: 'EUR', lines: []);
  const withdrawn = MatchBill(id: 'w-1', reference: 'R-70', stateWire: 'cancelled', withdrawn: true, grossCents: 900, currency: 'EUR', lines: []);

  test('a stored bill says its number, its state, its currency and what its lines come to with VAT', () {
    final read = MatchBill.fromJson(const {
      'id': 'b-1',
      'kind': 'bill',
      'state': 'approved',
      'original_reference': 'R-77',
      'currency': 'EUR',
      'purchase_lines': [
        {'line_no': 1, 'description': 'Coffee', 'service_id': null, 'quantity': 2, 'unit': 'kg', 'gross_cents': 4800, 'net_cents': 4000, 'tax_cents': 800, 'recognition_kind': 'operating'},
        {'line_no': 2, 'description': 'Tea', 'service_id': null, 'quantity': 1, 'unit': 'kg', 'gross_cents': 1200, 'net_cents': 1000, 'tax_cents': 200, 'recognition_kind': 'operating'},
      ],
    });
    expect((read.reference, read.stateWire, read.currency, read.grossCents), ('R-77', 'approved', 'EUR', 6000));
  });

  testWidgets('an order without a bill names none and offers to record it', (tester) async {
    await show(tester, holding(const []));
    expect(find.byType(ListTile), findsNothing);
    expect(billField(bill), findsOneWidget);
  });

  testWidgets('the bill of an order stands where the button stood: its number, its state and its amount', (tester) async {
    await show(tester, holding(const [first]));
    expect(texts(tester, 'b-1'), ['Supplier bill R-77', 'Approved · €60.00']);
    expect(tester.getSize(named('b-1')).height, greaterThanOrEqualTo(48));
    expect(billField(bill), findsNothing);
  });

  testWidgets('two bills have a line each, one without a number by what it is', (tester) async {
    await show(tester, holding(const [first, second]));
    expect(named('b-1'), findsOneWidget);
    expect(texts(tester, 'b-2'), ['Supplier bill', 'Awaiting approval · €12.50']);
  });

  testWidgets('a credit note is told as one and leaves the bill to be recorded', (tester) async {
    await show(tester, holding(const [credit]));
    expect(texts(tester, 'c-1').first, 'Credit note CN-3');
    expect(billField(bill), findsOneWidget);
  });

  testWidgets('a withdrawn bill is not named', (tester) async {
    await show(tester, holding(const [withdrawn]));
    expect(named('w-1'), findsNothing);
    expect(billField(bill), findsOneWidget);
  });

  testWidgets('whoever only reads the finances sees the bill and no button to record one', (tester) async {
    const reads = {WorkspacePermission.viewFinances};
    await show(tester, holding(const [first]), canWrite: false, rights: reads);
    expect(named('b-1'), findsOneWidget);
    await show(tester, holding(const []), canWrite: false, rights: reads);
    expect(billField(bill), findsNothing);
  });

  testWidgets('who may not read bills is told of none, and nothing is asked for them', (tester) async {
    var asked = 0;
    await show(tester, canWrite: false, rights: const {WorkspacePermission.viewMyMoney}, (order) {
      asked++;
      return holding(const [first])(order);
    });
    expect((named('b-1').evaluate().length, asked), (0, 0));
  });

  testWidgets('bills that could not be read are said, with the way to read them again', (tester) async {
    var fails = true;
    await show(tester, (order) => fails ? throw StateError('no answer') : holding(const [first])(order));
    expect(billField(bill), findsNothing, reason: 'it would claim that there is none');
    fails = false;
    await tapBill(tester, 'purchase-order-bill-retry');
    expect(named('b-1'), findsOneWidget);
  });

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
