// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the stock ports of the business being looked at, each over that business's own goods ledger (#4161, #4365),
// and the trace of a lot or a till's sold line back through it (#4432, #4436).
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../data/demo_order_supply.dart' show DemoSupplyOf;
import '../data/demo_orders_domain.dart' show OrderRefusal, OrderRefusalKind, SalesContributionReader;
import '../data/demo_sales_contribution.dart';
import '../data/demo_stock_queries.dart';
import '../data/demo_stock_trace.dart';
import '../data/demo_stock_trace_chain.dart';
import '../data/demo_stock_track_find.dart';
import '../data/demo_stock_where_is.dart';
import '../data/demo_till_lots.dart' show DemoTillStock;
import '../data/event_repository.dart' show FakeEventRepository;
import '../data/purchase_order_repository.dart';
import '../data/purchase_repository.dart';
import '../demo_fixture.dart';
import '../demo_space_orders.dart' show demoCustomerOrders;
import '../demo_space_pick.dart';
import '../demo_unit_overrides.dart';
import 'demo_routing_features.dart';
import 'demo_space_stock_kit.dart';
import 'demo_space_till_ports.dart' show DemoTills;

/// Who answers what an order of the open business still needs, for the person looking at it: refused without a right
/// over stock or purchases, with offers only for whoever may buy. Null where the business keeps no stock.
DemoSupplyOf? demoSupplyOf(Ref ref, DemoFixture fixture) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement)) return null;
  if (demoOpenSpace(ref) case DemoSpaceKey.home || DemoSpaceKey.shop) {
    final kit = DemoStocks.on(fixture).of(ref);
    return (orderId, needs, {required promised}) async {
      final may = kit.viewer.permissions;
      final buys = may.contains(WorkspacePermission.managePurchases);
      if (!buys && !may.contains(WorkspacePermission.viewStock) && !may.contains(WorkspacePermission.manageStock)) {
        throw const OrderRefusal(OrderRefusalKind.notAllowed);
      }
      await kit.seeded;
      return kit.supply.of(orderId, needs, promised: promised, buys: buys);
    };
  }
  return null;
}

/// Who answers what a document of the open business is estimated to earn, for the person looking at it: refused for
/// whoever may not read the documents or not see costs. Where the business keeps no stock there is nothing to say.
SalesContributionReader demoContributionOf(Ref ref, DemoFixture fixture) {
  final key = demoOpenSpace(ref);
  final keeps = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement) &&
      (key == DemoSpaceKey.home || key == DemoSpaceKey.shop);
  final kit = keeps ? DemoStocks.on(fixture).of(ref) : null;
  bool maySee() {
    final may = kit!.viewer.permissions;
    return may.contains(WorkspacePermission.viewFinances) ||
        may.contains(WorkspacePermission.managePurchases) && may.contains(WorkspacePermission.issueInvoices);
  }

  return DemoSalesContribution(
    demoCustomerOrders(fixture, key),
    fixture.stores.at(key).customerQuotes,
    kit == null
        ? null
        : (
            supply: kit.supply,
            articles: kit.reorder.articles,
            buysFrom: kit.config.buysFrom,
            seeded: kit.seeded,
            maySee: maySee,
          ),
  );
}

/// What a figure over the open business's money waits for: opening its stock writes the sales and credits it is seeded
/// with, and a business may open on its overview, before any page read the stock. Null where a business keeps none.
Future<void>? demoStockSeeded(Ref ref) {
  if (demoOpenSpace(ref) case DemoSpaceKey.home || DemoSpaceKey.shop) {
    final stock = ref.watch(stockQueriesProvider);
    return stock is DemoStockQueries ? stock.ready : null;
  }
  return null;
}

/// #4161 — the reference business keeps a small shop stock, and so does the shop (#4365): each its own goods ledger in
/// memory, made when first read and kept for the session, whoever the visitor looks as; its deliveries put away and its
/// cycle counts are parts of that same kit.
List<Override> demoStockPortOverrides(DemoStocks stocks) => [
  stockQueriesProvider.overrideWith(
    (ref) =>
        DemoStockQueries(stocks.of(ref).ledger, ready: stocks.of(ref).seeded),
  ),
  // #4169 — and edits its units, codes and places in memory.
  stockConfigCommandsProvider.overrideWith((ref) => stocks.of(ref).config),
  itemsOnSaleProvider.overrideWith((ref) => stocks.of(ref).onSale),
  supplierTermsReaderProvider.overrideWith(
    (ref) => stocks.of(ref).config,
  ), // #4521
  // #4294 — and keeps reorder points: two shop items are below theirs, read from that same stock.
  stockReorderProvider.overrideWith((ref) => stocks.of(ref).reorder),
  // #4293 — and keeps a registry of those items: barcode, price, cost, a home address.
  stockRegistryProvider.overrideWith((ref) => stocks.of(ref).registry),
  // #4359 — and resolves a scanned code (a place, an item, a carton) from its own registry and units.
  stockCodeResolverProvider.overrideWith((ref) => stocks.of(ref).codeResolver),
  // what a customer calls an article, asked on its two cards and on a document
  customerItemCodesPortProvider.overrideWith((ref) => stocks.of(ref).customerCodes),
  // #4363 — and keeps tags (an NFC chip on a shelf and on the mugs) in memory.
  stockTagsStoreProvider.overrideWith((ref) => stocks.of(ref).tags),
  // #4442
  ...demoUnitOverrides(
    stocks.units,
    stocks.conversions,
    (ref) => stocks.of(ref).ledger.itemList.map((i) => i.unit),
    (ref, ws, code) => stocks.of(ref).config.packages(ws, code),
  ),
  // #4435 — and keeps handling units (a pallet and a carton at the main store) over that same ledger.
  stockHandlingUnitsProvider.overrideWith((ref) => stocks.of(ref).units),
  // #4431 — the expiry report answers from the lots the Demo keeps with their dates.
  stockExpiryProvider.overrideWith((ref) => stocks.of(ref).expiry),
  // #4171 — and receives the deliveries of its orders into that stock.
  stockReceivingCommandsProvider.overrideWith((ref) => stocks.of(ref).receiving),
  // #4173 — and traces its goods to the orders they were put away from, and values them.
  stockTraceReaderProvider.overrideWith(
    (ref) => DemoStockTrace(
      stocks.of(ref).id,
      stocks.of(ref).ledger,
      ref.watch(purchaseOrderRepositoryProvider) as FakePurchaseOrderRepository,
      stocks.of(ref).receiving,
      ref.watch(purchaseRepositoryProvider) as FakePurchaseRepository,
      // the same answer as the return of the VAT takes
      deductsVat: () => switch (ref.mounted ? ref.read(eventRepositoryProvider) : null) {
        final FakeEventRepository log => log.inputVatOn?.call() ?? true,
        _ => true,
      },
    ),
  ),
  // #4170 — and moves, transfers between its sites and takes out of that same stock.
  stockOperationsProvider.overrideWith((ref) => stocks.of(ref).operations),
  // #4172 — and returns, corrects and counts on that same stock.
  stockReversalsProvider.overrideWith((ref) => stocks.of(ref).reversals),
  // #4361 — and keeps item groups: drinks (with hot drinks beneath) and homeware, the syrup keeping its own shelf life.
  itemGroupsProvider.overrideWith((ref) => stocks.of(ref).itemGroups),
  itemCompositionsProvider.overrideWith((ref) => stocks.of(ref).compositions),
  stockLabelsProvider.overrideWith((ref) => ref.watch(portStockLabelsProvider)),
  // #4434 — and answers where an item is, now and on a past day, from that same ledger.
  stockWhereIsProvider.overrideWith(
    (ref) => DemoStockWhereIs(stocks.of(ref).ledger, stocks.of(ref).tags, stocks.of(ref).expiry),
  ),
  // #4295 — and keeps a cycle count plan for its high-value shelf, whose task counts into those same counts.
  stockCycleCountsProvider.overrideWith((ref) => stocks.of(ref).cycleCounts),
];

/// #4432 — the whole chain of a lot, from the business's own ledger; #4436 — and of a line its till sold, read
/// backwards, and what carries a track ID: the lots, the pieces and those sales.
List<Override> demoStockTraceOverrides(
  DemoStocks stocks,
  DemoTills tills,
) => [
  // #4520 the stock from the ledger
  tillStockPortProvider.overrideWith(
    (ref) => DemoTillStock(stocks.of(ref).ledger, stocks.of(ref).itemGroups,
        ready: stocks.of(ref).seeded, enoughFor: stocks.of(ref).compositions.enoughFor),
  ),
  stockTraceChainReaderProvider.overrideWith(
    (ref) => DemoStockTraceChain(
      stocks.of(ref).ledger,
      sold: () => tills.of(ref).soldLines,
    ),
  ),
  stockTrackFinderProvider.overrideWith(
    (ref) => DemoStockTrackFind(
      stocks.of(ref).ledger,
      stocks.of(ref).expiry,
      stocks.of(ref).tags,
      sold: () => tills.of(ref).soldLines,
      held: () => ref.read(myPermissionsProvider),
    ),
  ),
];

/// What the goods of the open business are worth by storage place, null unless it [reads] a stock of its own, and where each
/// of its storage places stands, by its id.
({DemoStockTrace? worth, Future<Map<String, ({String kind, String id})?>> Function(String workspaceId) stands})
demoStockWorthOf(Ref ref, {required bool reads}) {
  final config = ref.watch(stockConfigCommandsProvider);
  return (
    worth: reads ? ref.watch(stockTraceReaderProvider) as DemoStockTrace : null,
    stands: (workspaceId) async => {
      for (final s in await config.places(workspaceId))
        s.id: switch (s.standing?.place) {
          final at? => (kind: at.kind, id: at.id),
          null => null,
        },
    },
  );
}

/// How many goods of [workspaceId] stand on its page of what to order again.
Future<int> demoGoodsToReorder(Ref ref, String workspaceId) async =>
    (await ref.read(stockReorderProvider).low(workspaceId)).length;

/// The variants of an item with their names, also those out of use, from the stock of the business [ref] has open: what a
/// line of a purchase order is checked against.
DemoVariantsOf demoItemVariants(Ref ref) =>
    (workspaceId, itemId) async => [
      for (final v in await ref.read(stockConfigCommandsProvider).variants(workspaceId, itemId))
        if (v.id case final id?) (id: id, label: v.label, active: v.active),
    ];
