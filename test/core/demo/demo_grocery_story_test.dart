// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4492 (row 11) -- what the Demo holds of a grocery shop's flow (order, receive, break down, part on the shelf, where
// is it, shelf life, stock value, sale, waste, ranking), read through the ports the screens read, in the two businesses
// that keep goods: the reference business a visitor lands in as the owner (Atelier du Marché), and the shop its member
// owns (Épicerie du Marché). Each step the Demo holds is asserted on its seeded records and on one command a visitor
// can run; each part it does not hold is a test named GAP that asserts what is missing, so the gap is a line of the run
// and its reason stays true. The invariant: the parts named here stay present, and a filled gap turns its line red.
import 'dart:io';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_routing.dart' show kDemoInstallationId;
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_shop_seed.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/handling_units.dart';
import 'package:deskilo/features/stock/domain/stock_expiry.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_visit.dart';
import '../../helpers/screens/demo_journeys.dart' show enterFromMyPlaces, pumpDemo;

/// The switches the ten steps need: the order, the stock with its lots, receiving, taking out, the units, the expiry
/// report and the till.
const _flow = [
  WorkspaceFeature.purchaseOrders,
  WorkspaceFeature.stockManagement,
  WorkspaceFeature.stockLots,
  WorkspaceFeature.stockReceiving,
  WorkspaceFeature.stockTakeOut,
  WorkspaceFeature.stockHandlingUnits,
  WorkspaceFeature.stockExpiryReport,
  WorkspaceFeature.counterReceipts,
];

const _mugs = 'demo-item-mugs';
const _beans = 'demo-item-beans';
const _milk = 'demo-item-milk';

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the Demo as [persona] on My spaces and answers the app's container and the spaces listed.
Future<(ProviderContainer, Set<String>)> _open(WidgetTester tester, DemoPersona persona) async {
  await pumpDemo(tester, persona: persona, openHub: false, size: const Size(390, 2400));
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/me/spaces');
  await _frames(tester);
  const place = 'my-space-$kDemoInstallationId:';
  final listed = {
    for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(place)).evaluate())
      (e.widget.key! as ValueKey<String>).value.substring(place.length),
  };
  return (ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))), listed);
}

ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// The reference business as its owner reads it, without a page.
Future<ProviderContainer> _owner() => DemoVisit().lookAs(DemoPersona.owner);

void main() {
  testWidgets('the reference business holds nine of the ten steps, each on goods of its own', (tester) async {
    const ws = demoFirstSpaceId;
    final (c, listed) = await _open(tester, DemoPersona.owner);
    expect(listed, contains(ws));
    expect(listed, isNot(contains(demoShopSpaceId)), reason: 'the owner the visitor lands as is not a member of the shop');
    final queries = c.read(stockQueriesProvider);
    final places = {for (final p in await c.read(stockConfigCommandsProvider).places(ws)) p.code: p.id};
    final main = places['MAIN']!;
    final shelf = places['SHELF-A']!;
    Future<ExactQuantity> held(String item, String place) async => [
      for (final r in (await queries.onHandPage(ws, itemId: item, locationId: place)).rows) r.quantity,
    ].fold<ExactQuantity>(ExactQuantity.zero, (s, q) => s + q);
    Future<ExactQuantity> onHand(String item) async => [
      for (final r in (await queries.onHandPage(ws, itemId: item)).rows) r.quantity,
    ].fold<ExactQuantity>(ExactQuantity.zero, (s, q) => s + q);

    // 1. order: an order awaited and one partly received, for goods the business keeps, with a unit and a price
    final orders = await c.read(purchaseOrderRepositoryProvider).fetchOrders(ws);
    // the orders shared with a linked business name goods the business keeps none of
    final awaited = orders.firstWhere((o) => o.state == PurchaseOrderState.sent && o.lines.first.serviceId != null);
    final partly = orders.firstWhere((o) => o.state == PurchaseOrderState.partlyReceived);
    expect(awaited.lines.first.serviceId, _mugs);
    expect((awaited.lines.first.unit, awaited.lines.first.unitPriceCents > 0), ('box', true));
    expect(partly.lines.first.serviceId, _beans);

    // 2. receive: what arrived of the partly received order is put away, at a cost, and the stock grows by it
    final before = await held(_beans, main);
    final put = await c.read(stockReceivingCommandsProvider).putAway(ws, 'demo-receipt-3', [
      PutAwayAllocation(lineNo: 1, quantity: '5', locationId: main, cost: const PutAwayCost.known(totalMinor: 8000)),
    ], 'grocery-story-put-away');
    expect(put.allocations.single.itemId, _beans);
    expect(await held(_beans, main), before + _q('5'));
    expect((await c.read(stockReceivingCommandsProvider).allocationsOfOrder(ws, partly.id)).map((a) => a.movementId), contains(put.allocations.single.movementId),
        reason: 'the order leads to what was put away of it');

    // 3. break down: a pallet and a carton stand in the main store; the pallet is unpacked where it stands
    final units = c.read(stockHandlingUnitsProvider);
    final pallet = (await units.page(ws)).rows.firstWhere((u) => u.kind == HandlingUnitKind.pallet);
    expect((await units.unit(ws, pallet.id))!.lines.single.itemId, _mugs);
    final mugsBefore = await held(_mugs, main);
    expect((await units.unpack(ws, 'grocery-story-unpack', unitId: pallet.id, revision: pallet.revision)).state, HandlingUnitState.unpacked);
    expect(await held(_mugs, main), mugsBefore, reason: 'unpacking changes no balance');

    // 4. part on the shelf: the mugs are split between the main store and a shelf, and a move refills the shelf
    final onShelf = await held(_mugs, shelf);
    expect(ExactQuantity.zero < onShelf && ExactQuantity.zero < mugsBefore, isTrue);
    await c.read(stockOperationsProvider).transfer(ws, [StockLineDraft(itemId: _mugs, quantity: '2', fromLocationId: main, toLocationId: shelf)], 'grocery-story-refill');
    expect(await held(_mugs, shelf), onShelf + _q('2'));

    // 9. waste: a mug is written off from the shelf
    await c.read(stockOperationsProvider).takeOut(ws, StockTakeOutReason.loss, [StockLineDraft(itemId: _mugs, quantity: '1', fromLocationId: shelf)], 'grocery-story-loss', loss: const StockLoss(cause: StockLossCause.damaged));
    expect((await queries.movementsPage(ws, limit: 5)).rows.first.reason, 'loss');

    // 5. where is it: every place of the mugs, what was sold and what was written off, and the places add up
    final where = await c.read(stockWhereIsProvider).whereIs(ws, _mugs);
    expect(where.balances, isTrue);
    expect({for (final p in where.real) p.locationCode}, containsAll(['MAIN', 'SHELF-A']));
    expect({for (final d in where.documents) d.reason}, containsAll(['sale', 'loss']));

    // 6. shelf life: something expired and something expiring, each at its place; the till reads the milk's lots, the expired one marked
    final expiry = await c.read(stockExpiryProvider).report(ws, const ExpiryQuery());
    expect(expiry.rows.any((r) => r.days < 0) && expiry.rows.any((r) => r.days >= 0), isTrue);
    expect(expiry.rows.every((r) => r.locationCode.isNotEmpty), isTrue);
    final lots = await c.read(tillLotsPortProvider)!.lots(ws, _milk);
    expect((lots.first.expired, lots.last.expired), (true, false));

    // 7. stock value: a known total, and the goods with no known cost left outside it
    final value = await c.read(stockTraceReaderProvider).valuation(ws);
    expect(value.knownTotalMinor, greaterThan(0));
    expect(value.complete, isFalse);
    expect([for (final u in value.uncosted) u.itemId], [_mugs]);

    // 8. sale: the counter's book holds issued receipts with goods lines, a litre of milk among them below its price; what
    // the till sells now leaves the stock
    final book = await c.read(counterBookPortProvider).book(ws);
    final sold = book.issued.expand((r) => r.lines).where((l) => l.goods).toList();
    expect(sold, isNotEmpty);
    final milk = await onHand(_milk);
    final till = c.read(tillPortProvider) as DemoTill;
    final sale = await till.sellForCash(ws, 'grocery-story-sale', itemId: _milk, name: 'Oat milk');
    expect(await onHand(_milk), milk - _q('1'));
    int litre(CounterBookLine l) => (l.grossMinor / double.parse(l.quantity)).round();
    final receipts = (await c.read(counterBookPortProvider).book(ws)).receipts;
    final full = litre(receipts.firstWhere((r) => r.id == sale).lines.single);
    final marked = sold.where((l) => l.label == 'Oat milk' && litre(l) < full);
    expect(marked, isNotEmpty, reason: 'the discount a supervisor approved on the Saturday');

    // every switch of the flow is on in this business
    expect(resolveEnabledFeatures(c.read(currentWorkspaceProvider).value!.featureFlags), containsAll(_flow));
  });

  testWidgets('the shop is entered by its owner, keeps goods, receives its order and sells it at its till (#4954)', (tester) async {
    final (c, listed) = await _open(tester, DemoPersona.member);
    expect(listed, containsAll([demoFirstSpaceId, demoShopSpaceId]), reason: 'the member owns the shop and belongs to the reference business');
    expect(DemoSpaceKey.listedAtStart, isNot(contains(DemoSpaceKey.shop)));
    await enterFromMyPlaces(tester, demoShopSpaceId);
    const ws = demoShopSpaceId;
    final on = resolveEnabledFeatures(demoShopSpace().featureFlags);
    expect(on, containsAll([WorkspaceFeature.purchaseOrders, WorkspaceFeature.stockManagement, WorkspaceFeature.stockLots, WorkspaceFeature.stockReceiving, WorkspaceFeature.stockTakeOut]));
    expect((await c.read(stockQueriesProvider).onHandPage(ws)).rows, isNotEmpty, reason: 'its ledger mirrors the reference business');
    expect((await c.read(stockTraceReaderProvider).valuation(ws)).knownTotalMinor, greaterThan(0));

    // #4954 -- the shop's one purchase-to-sale cycle, on its beans: the order awaited is received and put away, and the
    // till sells from the same stock
    Future<ExactQuantity> onHand() async => [
      for (final r in (await c.read(stockQueriesProvider).onHandPage(ws, itemId: _beans)).rows) r.quantity,
    ].fold<ExactQuantity>(ExactQuantity.zero, (s, q) => s + q);
    final order = (await c.read(purchaseOrderRepositoryProvider).fetchOrders(ws)).single;
    expect((order.state, order.lines.single.serviceId), (PurchaseOrderState.sent, _beans));
    final main = {for (final p in await c.read(stockConfigCommandsProvider).places(ws)) p.code: p.id}['MAIN']!;
    final start = await onHand();
    final put = await c.read(stockReceivingCommandsProvider).recordAndPutAway(
      ws,
      DeliveryDraft(orderId: order.id, orderRevision: order.revision, receivedOn: '2026-05-13', lines: const [(lineNo: 1, quantity: '6')]),
      [PutAwayAllocation(lineNo: 1, quantity: '6', locationId: main, cost: const PutAwayCost.known(totalMinor: 9900))],
      'shop-cycle-receive',
    );
    expect(put.allocations.single.itemId, _beans);
    expect(await onHand(), start + _q('6'), reason: 'the delivery is on the shelf');
    final till = c.read(tillPortProvider) as DemoTill;
    await till.sellForCash(ws, 'shop-cycle-sale-1', itemId: _beans, name: 'Coffee beans');
    await till.sellForCash(ws, 'shop-cycle-sale-2', itemId: _beans, name: 'Coffee beans');
    expect(await onHand(), start + _q('6') - _q('2'), reason: 'what the till sold left the same stock');
    expect((await c.read(counterBookPortProvider).book(ws)).receipts, hasLength(2), reason: 'each sale is a receipt of the shop');
    expect((await c.read(stockQueriesProvider).movementsPage(ws, limit: 5)).rows.first.reason, 'sale');
  });

  // ── what the Demo holds no record of ─────────────────────────────────────────────────────────────────────────────────
  // each line asserts its own reason: whoever fills the gap finds the line red and turns it into a step above
  test('GAP shop: its kind (0890) proposes stock, orders and the till (#4954), its owner added the expiry report, and it has no handling units', () {
    expect(_flow.toSet().difference(resolveEnabledFeatures(demoShopSpace().featureFlags)),
        {WorkspaceFeature.stockHandlingUnits});
  });

  test('GAP step 1-2: no goods on an open order are tracked by lot or date, so the put-away asks for neither', () async {
    final c = await _owner();
    final orders = await c.read(purchaseOrderRepositoryProvider).fetchOrders(demoFirstSpaceId);
    final goods = {
      for (final o in orders)
        if (o.state == PurchaseOrderState.sent || o.state == PurchaseOrderState.partlyReceived)
          for (final l in o.lines) ?l.serviceId,
    };
    expect(goods, containsAll([_mugs, _beans]));
    final items = c.read(stockConfigCommandsProvider);
    expect({for (final id in goods) (await items.item(demoFirstSpaceId, id))?.tracking ?? 'none'}, {'none'});
  });

  test('GAP step 2/5/6/7: a lot put away keeps its code, and the expiry report is a list of its own that does not learn it', () async {
    final c = await _owner();
    const ws = demoFirstSpaceId;
    final main = {for (final p in await c.read(stockConfigCommandsProvider).places(ws)) p.code: p.id}['MAIN']!;
    Future<Set<String?>> lotsReported() async =>
        {for (final r in (await c.read(stockExpiryProvider).report(ws, const ExpiryQuery(horizonDays: 365))).rows) r.lotCode};
    final before = await lotsReported();
    await c.read(stockReceivingCommandsProvider).putAway(ws, 'demo-receipt-3', [
      PutAwayAllocation(lineNo: 1, quantity: '1', locationId: main, lotCode: 'BEANS-7', expiresOn: '2026-05-20'),
    ], 'grocery-gap-lot');
    expect(await lotsReported(), before);
  });

  test('GAP step 3: the pallet and the carton hold loose goods of no lot, and no lot is traced into a unit', () async {
    final c = await _owner();
    const ws = demoFirstSpaceId;
    final units = c.read(stockHandlingUnitsProvider);
    for (final u in (await units.page(ws)).rows) {
      final held = (await units.unit(ws, u.id))!;
      expect(held.children, isEmpty, reason: u.id);
      expect({for (final l in held.lines) (l.lotId, l.expiresOn)}, {(null, null)}, reason: u.id);
    }
    final trace = await units.lotTrace(ws, itemId: _milk, lotId: 'MILK-12');
    expect([...trace.held, ...trace.repacks], isEmpty);
  });

  test('GAP step 6: the milk of the expiry report stands in two lots, the milk of the ledger in none', () async {
    final c = await _owner();
    const ws = demoFirstSpaceId;
    final reported = (await c.read(stockExpiryProvider).report(ws, const ExpiryQuery())).rows.where((r) => r.itemId == _milk);
    expect({for (final r in reported) r.lotCode}, {'MILK-09', 'MILK-12'});
    final held = (await c.read(stockQueriesProvider).onHandPage(ws, itemId: _milk)).rows;
    expect(held, isNotEmpty);
    expect({for (final r in held) r.lotCode}, {null});
  });

  test('GAP step 9: nothing was written off before the visitor does it (the command works, asserted above)', () async {
    final c = await _owner();
    expect({for (final m in (await c.read(stockQueriesProvider).movementsPage(demoFirstSpaceId, limit: 200)).rows) m.reason},
        isNot(contains('loss')));
  });

  test('GAP step 10: the figures of the till are sums of the day, none of them by product', () async {
    final figures = File('supabase/schema/functions/kpi_till_figures.sql').readAsStringSync();
    expect(figures, contains('till_sales'));
    expect(figures, isNot(contains('counter_receipt_lines')), reason: 'the app ranks no product sold at the till, nor does the Demo');
  });
}
