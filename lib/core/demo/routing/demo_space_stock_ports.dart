// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the stock ports of the business being looked at, each over that business's own goods ledger (#4161, #4365),
// and the trace of a lot or a till's sold line back through it (#4432, #4436).
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../data/demo_stock_cycle_counts.dart';
import '../data/demo_stock_queries.dart';
import '../data/demo_stock_receiving_commands.dart';
import '../data/demo_stock_trace.dart';
import '../data/demo_stock_trace_chain.dart';
import '../data/demo_stock_track_find.dart';
import '../data/demo_stock_where_is.dart';
import '../data/demo_till.dart';
import '../data/demo_till_lots.dart' show DemoTillStock;
import '../data/purchase_order_repository.dart';
import '../data/purchase_repository.dart';
import '../demo_space_pick.dart';
import '../demo_unit_overrides.dart';
import 'demo_routing_features.dart';
import 'demo_space_stock_kit.dart';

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
/// memory, made when first read and kept for the session; the reference business's purchase orders, deliveries and
/// cycle counts stay its own.
List<Override> demoStockPortOverrides(DemoStocks stocks) => [
  stockQueriesProvider.overrideWith(
    (ref) =>
        DemoStockQueries(stocks.of(ref).ledger, ready: stocks.of(ref).seeded),
  ),
  // #4169 — and edits its units, codes and places in memory.
  stockConfigCommandsProvider.overrideWith((ref) => stocks.of(ref).config),
  supplierTermsReaderProvider.overrideWith(
    (ref) => stocks.of(ref).config,
  ), // #4521
  // #4294 — and keeps reorder points: two shop items are below theirs, read from that same stock.
  stockReorderProvider.overrideWith((ref) => stocks.of(ref).reorder),
  // #4293 — and keeps a registry of those items: barcode, price, cost, a home address.
  stockRegistryProvider.overrideWith((ref) => stocks.of(ref).registry),
  // #4359 — and resolves a scanned code (a place, an item, a carton) from its own registry and units.
  stockCodeResolverProvider.overrideWith((ref) => stocks.of(ref).codeResolver),
  // #4363 — and keeps tags (an NFC chip on a shelf and on the mugs) in memory.
  stockTagsStoreProvider.overrideWith((ref) => stocks.of(ref).tags),
  // #4442
  ...demoUnitOverrides(
    (ref) => stocks.of(ref).ledger.itemList.map((i) => i.unit),
    (ref, ws, code) => stocks.of(ref).config.packages(ws, code),
  ),
  // #4435 — and keeps handling units (a pallet and a carton at the main store) over that same ledger.
  stockHandlingUnitsProvider.overrideWith((ref) => stocks.of(ref).units),
  // #4431 — the expiry report answers from the lots the Demo keeps with their dates.
  stockExpiryProvider.overrideWith((ref) => stocks.of(ref).expiry),
  // #4171 — and receives the deliveries of its orders into that stock.
  stockReceivingCommandsProvider.overrideWith(
    (ref) => DemoStockReceivingCommands(
      stocks.of(ref).id,
      ref.watch(purchaseOrderRepositoryProvider) as FakePurchaseOrderRepository,
      stocks.of(ref).config,
      stocks.of(ref).ledger,
      tags: stocks.of(ref).tags,
    ),
  ),
  // #4173 — and traces its goods to the orders they were put away from, and values them.
  stockTraceReaderProvider.overrideWith(
    (ref) => DemoStockTrace(
      stocks.of(ref).id,
      stocks.of(ref).ledger,
      ref.watch(purchaseOrderRepositoryProvider) as FakePurchaseOrderRepository,
      ref.watch(stockReceivingCommandsProvider) as DemoStockReceivingCommands,
      ref.watch(purchaseRepositoryProvider) as FakePurchaseRepository,
    ),
  ),
  // #4170 — and moves, transfers between its sites and takes out of that same stock.
  stockOperationsProvider.overrideWith((ref) {
    // #4871 -- the ledger follows the business's own setting: stock may go below zero when it says so
    stocks.of(ref).ledger.core.allowNegative = () =>
        ref.read(currentSettingsProvider).value?.read<bool>('stock.allow_negative') ?? false;
    return stocks.of(ref).operations;
  }),
  // #4172 — and returns, corrects and counts on that same stock.
  stockReversalsProvider.overrideWith((ref) => stocks.of(ref).reversals),
  // #4361 — and keeps item groups: drinks (with hot drinks beneath) and homeware, the syrup keeping its own shelf life.
  itemGroupsProvider.overrideWith((ref) => stocks.of(ref).itemGroups),
  stockLabelsProvider.overrideWith((ref) => ref.watch(portStockLabelsProvider)),
  // #4434 — and answers where an item is, now and on a past day, from that same ledger.
  stockWhereIsProvider.overrideWith(
    (ref) => DemoStockWhereIs(stocks.of(ref).ledger, stocks.of(ref).tags),
  ),
  // #4295 — and keeps a cycle count plan for its high-value shelf, whose task counts into those same counts.
  stockCycleCountsProvider.overrideWith(
    (ref) => DemoStockCycleCounts(
      stocks.of(ref).id,
      stocks.of(ref).ledger,
      stocks.of(ref).reversals,
      stocks.of(ref).registry,
      stocks.of(ref).tags,
      () => ref.read(myPermissionsProvider),
      (ref.watch(
        purchaseOrderRepositoryProvider,
      ) as FakePurchaseOrderRepository).now,
    ),
  ),
];

/// #4432 — the whole chain of a lot, from the business's own ledger; #4436 — and of a line its till sold, read
/// backwards, and what carries a track ID: the lots, the pieces and those sales.
List<Override> demoStockTraceOverrides(
  DemoStocks stocks,
  DemoSpaces<DemoTill> tills,
) => [
  // #4520 the stock from the ledger
  tillStockPortProvider.overrideWith(
    (ref) => DemoTillStock(stocks.of(ref).ledger, stocks.of(ref).itemGroups, ready: stocks.of(ref).seeded),
  ),
  stockTraceChainReaderProvider.overrideWith(
    (ref) => DemoStockTraceChain(
      stocks.of(ref).ledger,
      sold: () => demoPickSpace(ref, tills).soldLines,
    ),
  ),
  stockTrackFinderProvider.overrideWith(
    (ref) => DemoStockTrackFind(
      stocks.of(ref).ledger,
      stocks.of(ref).expiry,
      stocks.of(ref).tags,
      sold: () => demoPickSpace(ref, tills).soldLines,
      held: () => ref.read(myPermissionsProvider),
    ),
  ),
];
