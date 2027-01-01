// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4964 -- a supplier bill compared with each order line's ordered, accepted, previously billed and proposed
// quantities and prices (purchase_line_match.dart), on the partial-delivery fixture #4963 and #4968 share. An order
// of 10 at EUR 5 net received 6 and billed 8 shows 2 unmatched and EUR 10 net exposure; a bill for 6 matches; once
// those 6 are billed, a second bill cannot silently reuse the same receipt, and of two bills awaiting approval
// against the same 6 the second is stopped when the first is approved. A further delivery, a return and a supplier
// credit reconcile. A bill to no order, in another currency, an advance, freight and a unit with no conversion are
// not compared, each with its reason; only whoever captures or decides purchases sees the comparison.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/features/money/application/purchase_bill_match.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_line_match_section.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/partial_delivery.dart';

ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// The order of the acceptance: 10 pieces at EUR 5 net.
Future<PartialDelivery> _tenAtFive() => sentDemoOrder(10, unit: 'pcs', unitPriceCents: 500);

Future<void> _bill(PartialDelivery f, String id, double quantity, int net, {PurchaseState state = PurchaseState.pending}) =>
    billOrder(f, id, quantity: quantity, netCents: net, state: state, line: (kind: PurchaseKind.bill, item: 'demo-item-beans', unit: 'pcs'));

Future<BillComparison> _compare(PartialDelivery f, String id) async =>
    (await readBillMatch(f.orders, workspaceId: 'ws-1', billId: id, currency: 'EUR')).comparison;

Future<void> _approve(PartialDelivery f, String id) =>
    f.bills.decideBill('ws-1', id, 1, approve: true, reason: '', requestId: 'approve-$id');

MatchBillLine _line(double quantity, int net, {String? item = 'demo-item-beans', String unit = 'pcs', String text = 'Goods'}) =>
    MatchBillLine(serviceId: item, description: text, quantity: orderQuantityOf(quantity), unit: unit, netCents: net);

/// What the lines a new bill against the order of [of] starts with come to.
BillAmounts _startOf(OrderBills of) {
  final lines = billLinesOf(of, useOf: (_) => (purpose: PurchasePurpose.stock, isService: false, deductiblePct: 100));
  return (grossCents: lines.fold(0, (s, l) => s + l.grossCents), taxCents: lines.fold(0, (s, l) => s + (l.taxCents ?? 0)));
}

void main() {
  group('a bill that takes the lines of its order', () {
    BillLineUse use(PurchaseOrderLine _) => (purpose: PurchasePurpose.stock, isService: false, deductiblePct: 100);

    test('three delivered lines come over with item, unit, price and VAT, and match the order', () {
      final of = _threeLines(received: const [8, 2, 1.5]);
      final lines = billLinesOf(of, useOf: use);
      expect(lines, hasLength(3));
      expect(
        (lines.first.item, lines.first.grossCents, lines.first.taxCents, lines.first.taxRatePercent, lines.first.recoverableTaxCents),
        (const PurchaseItem(serviceId: 'beans', quantity: 8, unit: 'kg'), 24000, 4000, 20.0, 4000),
      );
      expect((lines[1].chargedQuantity, lines[1].chargedUnit, lines[1].description), (2.0, 'h', 'Set-up'));
      expect(lines.last.taxCents, 0, reason: 'an order line without VAT is "No VAT"');
      final compared = compareBill(of: of, billCurrency: 'EUR', proposed: [for (final l in lines) MatchBillLine.ofDraft(l)]);
      expect(compared.lines, hasLength(3));
      expect(compared.matches, isTrue);
    });

    test('two variants of one item: the bill names each, and each is compared with its own line', () {
      PurchaseOrderLine shirt(int no, String variant, double quantity) => PurchaseOrderLine(
        lineNo: no,
        description: 'Shirt',
        variant: variant,
        serviceId: 'shirt',
        quantity: quantity,
        unitPriceCents: 1000,
        receivedQuantity: orderQuantityOf(quantity),
      );
      final of = OrderBills(
        order: PurchaseOrder(
          id: 'o-1',
          reference: 'PO-1',
          supplierId: 'sup-1',
          supplierName: 'Atelier Plume',
          state: PurchaseOrderState.received,
          currency: 'EUR',
          revision: 1,
          lines: [shirt(1, 'Colour: Red', 2), shirt(2, 'Colour: Blue', 3)],
        ),
        receipts: const [],
        bills: const [],
      );
      final lines = billLinesOf(of, useOf: use);
      expect([for (final l in lines) l.description], ['Shirt · Colour: Red', 'Shirt · Colour: Blue']);
      final compared = compareBill(of: of, billCurrency: 'EUR', proposed: [for (final l in lines) MatchBillLine.ofDraft(l)]);
      expect([for (final c in compared.lines) (c.line.lineNo, c.proposed.text)], [(1, '2'), (2, '3')]);
      expect(compared.matches, isTrue);
    });

    test('6 of 8 delivered at 25.00 starts at 150.00 net, and what did not arrive is left out', () {
      final lines = billLinesOf(_threeLines(received: const [6, 0, 0]), useOf: use);
      expect(lines.single.grossCents - lines.single.taxCents!, 15000);
      expect(lines.single.chargedQuantity, 6);
    });

    test('what an earlier bill charged is taken off; nothing accepted yet charges all that was ordered', () {
      final earlier = MatchBill(
        id: 'b1',
        approved: true,
        lines: [MatchBillLine(serviceId: 'beans', quantity: orderQuantityOf(5), unit: 'kg', netCents: 12500)],
      );
      expect(billLinesOf(_threeLines(received: const [6, 0, 0], bills: [earlier]), useOf: use).single.chargedQuantity, 1);
      final all = billLinesOf(_threeLines(received: const [0, 0, 0]), useOf: use);
      expect([for (final l in all) l.chargedQuantity], [8, 2, 1.5]);
    });

    test('the lines come to what the bill as a whole starts at', () {
      final unnamed = MatchBill(id: 'b1', approved: true, lines: [MatchBillLine(quantity: orderQuantityOf(1), netCents: 20500)]);
      final of = _threeLines(received: const [8, 2, 1.5], bills: [unnamed]);
      final lines = billLinesOf(of, useOf: use);
      expect(lines, hasLength(2), reason: 'the earlier bill took the first line whole');
      expect(lines.fold(0, (s, l) => s + l.grossCents), _startOf(of).grossCents);
    });
  });

  group('order 10 at EUR 5 net, receive 6', () {
    test('a bill for 8 shows 2 unmatched and EUR 10 net exposure', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      await _bill(f, 'b8', 8, 4000);
      final c = await _compare(f, 'b8');
      final l = c.lines.single;
      expect([l.ordered, l.accepted, l.billedBefore, l.proposed], [_q('10'), _q('6'), ExactQuantity.zero, _q('8')]);
      expect(l.unmatched, _q('2'));
      expect(l.exposureCents, 1000);
      expect(l.priceDifferenceCents, 0);
      expect(c.exposureCents, 1000);
      expect(c.matches, isFalse);
    });

    test('a bill for 6 matches', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      await _bill(f, 'b6', 6, 3000);
      final c = await _compare(f, 'b6');
      expect(c.lines.single.unmatched, ExactQuantity.zero);
      expect(c.exposureCents, 0);
      expect(c.matches, isTrue);
    });

    test('a price above the order is exposure though the quantity matches', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      await _bill(f, 'b6', 6, 3300);
      final l = (await _compare(f, 'b6')).lines.single;
      expect(l.unmatched, ExactQuantity.zero);
      expect(l.priceDifferenceCents, 300);
      expect(l.exposureCents, 300);
    });

    test('after billing those 6, a second bill cannot silently reuse the same receipt', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      await _bill(f, 'b1', 6, 3000);
      await _approve(f, 'b1');
      await _bill(f, 'b2', 6, 3000);
      final view = await readBillMatch(f.orders, workspaceId: 'ws-1', billId: 'b2', currency: 'EUR');
      final l = view.comparison.lines.single;
      expect(l.billedBefore, _q('6'));
      expect(l.available, ExactQuantity.zero);
      expect(l.unmatched, _q('6'));
      expect(l.exposureCents, 3000);
      expect(view.comparison.matches, isFalse);
      expect([for (final b in view.earlier) (b.id, b.approved)], [('b1', true)]);
      // #4968's variance, by the same rule the server holds with, holds it too: nothing is left to charge
      final order = await theOrder(f);
      expect(
        varianceHeld(
          billedNetCents: 3000,
          expectedCents: expectedPayableCents(acceptedCents: order.acceptedCents, billedBeforeCents: 3000),
          tolerancePercent: 0,
        ),
        isTrue,
      );
    });

    test('two bills awaiting approval against the same 6: each sees the other; approving one stops the other', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      await _bill(f, 'b1', 6, 3000);
      await _bill(f, 'b2', 6, 3000);
      final seen1 = await _compare(f, 'b1');
      final seen2 = await _compare(f, 'b2');
      for (final seen in [seen1, seen2]) {
        expect(seen.matches, isTrue);
        expect(seen.lines.single.pendingElsewhere, _q('6'));
      }
      await _approve(f, 'b1');
      final fresh2 = await _compare(f, 'b2');
      expect(fresh2.lines.single.unmatched, _q('6'));
      expect(billMatchWorsened(seen2, fresh2), isTrue, reason: 'the second approval is stopped and shown again');
      expect(billMatchWorsened(fresh2, fresh2), isFalse);
      expect(billMatchWorsened(seen1, await _compare(f, 'b1')), isFalse, reason: 'the approved bill itself is unchanged');
    });
  });

  group('deliver 4 more, return 1, apply a supplier credit', () {
    test('the evidence and the balances reconcile, with no second stock movement', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      await _bill(f, 'a', 6, 3000, state: PurchaseState.approved);
      await deliver(f, '4', requestId: 'delivery-2');
      await deliver(f, '4', requestId: 'delivery-2'); // a retry answers once
      await _bill(f, 'b', 4, 2000, state: PurchaseState.approved);
      await billOrder(f, 'credit', quantity: 1, netCents: 500, state: PurchaseState.approved,
          line: (kind: PurchaseKind.creditNote, item: 'demo-item-beans', unit: 'pcs'));
      final order = await theOrder(f);
      final of = (await f.orders.fetchOrderBills('ws-1', order.id))!;
      final returned = {1: _q('1')};
      final c = compareBill(of: of, billCurrency: 'EUR', proposed: [_line(1, 500)], billId: 'next', returned: returned);
      final l = c.lines.single;
      expect(l.accepted, _q('9'), reason: '6 + 4 received, 1 returned');
      expect(l.billedBefore, _q('9'), reason: '6 + 4 billed, 1 credited');
      // what the kept goods come to equals what stands billed: 9 at EUR 5 against 30 + 20 - 5
      expect(acceptedGoodsCents([(accepted: l.accepted, unitPriceCents: 500)]), 3000 + 2000 - 500);
      expect(l.unmatched, _q('1'), reason: 'nothing is left to charge');
      expect(l.exposureCents, 500);
      // two deliveries, one stock receipt each: the bills and the credit moved no goods
      expect(of.receipts, hasLength(2));
      expect(order.lines.single.receivedQuantity, _q('10'));
      expect(order.state, PurchaseOrderState.received);
    });
  });

  group('what is not compared says why', () {
    test('a bill to no order is not compared and is still approved', () async {
      final f = await _tenAtFive();
      await billOrder(f, 'n', quantity: 1, netCents: 1200);
      f.orders.billOrders.remove('n');
      final view = await readBillMatch(f.orders, workspaceId: 'ws-1', billId: 'n', currency: 'EUR');
      expect(view.comparison.whole, LineMatchSkip.noOrder);
      expect(view.comparison.matches, isFalse);
      await _approve(f, 'n');
      expect((await f.bills.fetchDetail('ws-1', 'n')).summary.state, PurchaseState.approved);
    });

    test('another currency than the order is not supported yet', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      final of = await f.orders.fetchOrderBills('ws-1', (await theOrder(f)).id);
      expect(compareBill(of: of, billCurrency: 'USD', proposed: [_line(6, 3000)]).whole, LineMatchSkip.otherCurrency);
    });

    test('freight, an advance and a unit with no conversion are not compared; a box converts exactly', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      final of = await f.orders.fetchOrderBills('ws-1', (await theOrder(f)).id);
      final advance = MatchBillLine(serviceId: 'demo-item-beans', quantity: _q('1'), netCents: 100, advance: true);
      final c = compareBill(
        of: of,
        billCurrency: 'EUR',
        proposed: [_line(1, 900, item: null, text: 'Freight'), advance, _line(1, 6000, unit: 'box')],
      );
      expect(c.lines, isEmpty);
      expect([for (final s in c.notCompared) s.why], [LineMatchSkip.notOnOrder, LineMatchSkip.advance, LineMatchSkip.unit]);
      ({int num, int den})? box(String from, String to) => from == 'box' && to == 'pcs' ? (num: 12, den: 1) : null;
      final boxed = compareBill(of: of, billCurrency: 'EUR', proposed: [_line(0.5, 3000, unit: 'box')], unitStep: box);
      expect(boxed.lines.single.proposed, _q('6'));
      expect(boxed.matches, isTrue);
    });
  });

  group('what a new bill starts at', () {
    test('nothing accepted: the order total, which the dialog takes', () async {
      final f = await _tenAtFive();
      expect(_startOf((await f.orders.fetchOrderBills('ws-1', (await theOrder(f)).id))!), (grossCents: 5000, taxCents: 0));
    });

    test('the accepted goods, less what approved bills charged; nothing once all of it is billed', () async {
      final f = await _tenAtFive();
      Future<BillAmounts> start() async => _startOf((await f.orders.fetchOrderBills('ws-1', (await theOrder(f)).id))!);
      await deliver(f, '6');
      expect(await start(), (grossCents: 3000, taxCents: 0));
      await _bill(f, 'waiting', 2, 1000);
      expect(await start(), (grossCents: 3000, taxCents: 0), reason: 'a bill awaiting approval has charged nothing yet');
      await _bill(f, 'b4', 4, 2000, state: PurchaseState.approved);
      expect(await start(), (grossCents: 1000, taxCents: 0));
      await _bill(f, 'b2', 2, 1000, state: PurchaseState.approved);
      expect(await start(), (grossCents: 0, taxCents: 0));
    });

    test('an approved bill that names no item lowers it too', () async {
      final f = await _tenAtFive();
      await deliver(f, '6');
      await billOrder(f, 'plain', quantity: 1, netCents: 1200, state: PurchaseState.approved,
          line: (kind: PurchaseKind.bill, item: null, unit: ''));
      final of = (await f.orders.fetchOrderBills('ws-1', (await theOrder(f)).id))!;
      expect(_startOf(of), (grossCents: 1800, taxCents: 0));
    });
  });

  testWidgets('8 ordered at EUR 25, 6 accepted: a bill against the order starts at EUR 150, and one entered for 8 takes '
      'the accepted 6', (tester) async {
    tester.view.physicalSize = const Size(1440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = await sentDemoOrder(8, unit: 'pcs', unitPriceCents: 2500);
    await deliver(f, '6');
    final order = await theOrder(f);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          purchaseOrderRepositoryProvider.overrideWithValue(f.orders),
          purchaseRepositoryProvider.overrideWithValue(f.bills),
          enabledFeatureKeysProvider.overrideWithValue({purchaseOrdersKey, purchaseAnalyticsKey}),
          servicesProvider.overrideWith((ref) async => const [
            ServiceItem(id: 'demo-item-beans', workspaceId: 'ws-1', name: 'Goods', priceCents: 0, active: true),
          ]),
          suppliersProvider.overrideWith((ref, ws) async => [Supplier(id: f.supplierId, number: '401', name: 'Alpha')]),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const ValueKey('open'),
                onPressed: () => unawaited(showPurchaseBillDialog(context, 'ws-1')),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    Finder field(String key) => find.byKey(ValueKey(key));
    String typed(String key) =>
        tester.widget<EditableText>(find.descendant(of: field(key), matching: find.byType(EditableText))).controller.text;
    // taps what is found, then lets the menus and the reads of the order's bills finish
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(field('open'));
    await tap(field('purchase-order-link'));
    await tap(find.textContaining(order.reference).last);
    expect(typed('purchase-gross'), '150');

    // the paper says 8: the comparison offers the 6 that were accepted
    await tap(field('purchase-line-more'));
    await tap(field('purchase-item'));
    await tap(find.text('Goods').last);
    await tester.enterText(field('purchase-quantity'), '6');
    await tester.pumpAndSettle();
    expect(field('purchase-match-take-1'), findsNothing, reason: 'the bill charges what was accepted');
    await tester.enterText(field('purchase-quantity'), '8');
    await tester.enterText(field('purchase-gross'), '200');
    await tester.pumpAndSettle();
    await tap(field('purchase-match-take-1'));
    expect(typed('purchase-quantity'), '6');
    expect(typed('purchase-gross'), '150');
    expect(field('purchase-match-take-1'), findsNothing);
    expect(field('purchase-match-ok'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only whoever captures or decides purchases sees the comparison, at entry and at approval', (tester) async {
    final f = await _tenAtFive();
    await deliver(f, '6');
    await _bill(f, 'b8', 8, 4000);
    final orders = _CountingOrders(f.orders);
    Future<void> pump(Widget child) => tester.pumpWidget(
      ProviderScope(
        overrides: [
          purchaseOrderRepositoryProvider.overrideWithValue(orders),
          enabledFeatureKeysProvider.overrideWithValue({purchaseOrdersKey}),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    const b8 = PurchaseSummary(id: 'b8', kind: PurchaseKind.bill, state: PurchaseState.pending, category: 'goods', reference: 'INV-b8', currency: 'EUR');
    await pump(const PurchaseLineMatchSection(workspaceId: 'ws-1', bill: b8, canCapture: false, canDecide: false));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('purchase-line-match')), findsNothing);
    expect(orders.reads, 0, reason: 'nothing of the order is read for a customer-facing user');

    await pump(const PurchaseLineMatchSection(workspaceId: 'ws-1', bill: b8, canCapture: false, canDecide: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('purchase-match-unmatched-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-match-take-1')), findsNothing, reason: 'a saved bill stands as on paper');
    expect(find.byKey(const ValueKey('purchase-match-exposure')), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-match-order')), findsOneWidget);
    expect(orders.reads, greaterThan(0));

    // covered to the last unit, and dearer than ordered: the price is told, never "0 not covered"
    final orderId = (await theOrder(f)).id;
    await pump(PurchaseBillEntryMatch(workspaceId: 'ws-1', orderId: orderId, currency: 'EUR', proposed: [_line(6, 3600)]));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('purchase-match-price-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-match-unmatched-1')), findsNothing);

    await pump(PurchaseBillEntryMatch(workspaceId: 'ws-1', orderId: orderId, currency: 'EUR', proposed: [_line(6, 3000)]));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('purchase-match-ok')), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-match-bill-b8')), findsOneWidget, reason: 'the bill awaiting approval is linked');
  });

  testWidgets('the quantities of the comparison carry the word of their unit in the language of the reader', (tester) async {
    final f = await sentDemoOrder(10, unit: 'piece', unitPriceCents: 500);
    await deliver(f, '1');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          purchaseOrderRepositoryProvider.overrideWithValue(f.orders),
          enabledFeatureKeysProvider.overrideWithValue({purchaseOrdersKey}),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: PurchaseBillEntryMatch(workspaceId: 'ws-1', orderId: (await theOrder(f)).id, currency: 'EUR', proposed: [_line(10, 5000, unit: 'piece')]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('10 pièces'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\b1 pièce\b')), findsOneWidget);
    expect(find.textContaining(RegExp(r'\bpiece\b')), findsNothing);
  });
}

class _CountingOrders extends FakePurchaseOrderRepository {
  _CountingOrders(FakePurchaseOrderRepository of)
    : _of = of,
      super(suppliers: of.suppliers, services: of.services, now: of.now);

  final FakePurchaseOrderRepository _of;
  int reads = 0;

  @override
  Future<String?> billOrderId(String workspaceId, String purchaseId) {
    reads++;
    return _of.billOrderId(workspaceId, purchaseId);
  }

  @override
  Future<OrderBills?> fetchOrderBills(String workspaceId, String orderId) {
    reads++;
    return _of.fetchOrderBills(workspaceId, orderId);
  }
}

/// An order of 8 kg of beans at 25.00, 2 hours at 50.00 and 1.5 of a line without VAT at 10.00, with what was accepted of each.
OrderBills _threeLines({required List<num> received, List<MatchBill> bills = const []}) {
  PurchaseOrderLine line(int n, String text, double quantity, int price, {String? item, String unit = '', double? vat}) => PurchaseOrderLine(
    lineNo: n,
    description: text,
    quantity: quantity,
    unitPriceCents: price,
    serviceId: item,
    unit: unit,
    vatRatePercent: vat,
    receivedQuantity: orderQuantityOf(received[n - 1]),
  );
  return OrderBills(
    order: PurchaseOrder(
      id: 'o-1',
      reference: 'PO-1',
      supplierId: 'sup-1',
      supplierName: 'Atelier Plume',
      state: PurchaseOrderState.sent,
      currency: 'EUR',
      revision: 1,
      lines: [
        line(1, 'Beans', 8, 2500, item: 'beans', unit: 'kg', vat: 20),
        line(2, 'Set-up', 2, 5000, unit: 'h', vat: 20),
        line(3, 'Stamps', 1.5, 1000),
      ],
    ),
    receipts: const [],
    bills: bills,
  );
}
