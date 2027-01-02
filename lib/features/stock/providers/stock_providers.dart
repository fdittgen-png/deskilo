// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async' as async show AsyncError;
import 'dart:async' show FutureRecord2, ParallelWaitError;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/settings/active_settings.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../../money/providers/bank_statement_providers.dart' show shownWithSupplierNames;
import '../../money/providers/money_providers.dart';
import '../../money/providers/purchase_order_providers.dart';
import '../../money/providers/supplier_providers.dart' show shownWithSuppliers;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/port_stock_labels.dart';
import '../application/stock_walk.dart';
import '../data/supabase_item_groups.dart';
import '../data/supabase_items_on_sale.dart';
import '../data/supabase_stock_code_resolver.dart';
import '../data/supabase_stock_config_commands.dart';
import '../data/supabase_stock_expiry.dart';
import '../data/supabase_stock_handling_units.dart';
import '../data/supabase_stock_labels.dart';
import '../data/supabase_stock_operations.dart';
import '../data/supabase_stock_queries.dart';
import '../data/supabase_stock_receiving_commands.dart';
import '../data/supabase_stock_registry.dart';
import '../data/supabase_stock_reorder.dart';
import '../data/supabase_stock_reversals.dart';
import '../data/supabase_stock_tags.dart';
import '../data/supabase_stock_trace.dart';
import '../data/supabase_stock_trace_chain.dart';
import '../data/supabase_stock_track_find.dart';
import '../data/supabase_stock_where_is.dart';
import '../data/supabase_supplier_terms_reader.dart';
import '../domain/handling_units.dart';
import '../domain/item_groups.dart';
import '../domain/item_labels.dart';
import '../domain/on_hand_by_place.dart';
import '../domain/stock_code_resolver.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_expiry.dart';
import '../domain/stock_operations.dart';
import '../domain/stock_page.dart';
import '../domain/stock_queries.dart';
import '../domain/stock_receiving.dart';
import '../domain/stock_registry.dart';
import '../domain/stock_reorder.dart';
import '../domain/stock_reversals.dart';
import '../domain/stock_service_creator.dart';
import '../domain/stock_tags.dart';
import '../domain/stock_trace.dart';
import '../domain/stock_trace_chain.dart';
import '../domain/stock_track_find.dart';
import '../domain/stock_variants.dart' show SupplierTermsReader;
import '../domain/stock_where_is.dart';
import '../presentation/stock_expiry_printer.dart';
import 'recorded_stock.dart';

export 'stock_cycle_count_providers.dart';

/// #4161 -- the stock reads of the selected business. The Demo and the tests
/// replace it.
final stockQueriesProvider = Provider<StockQueries>(
  (ref) => SupabaseStockQueries(ref.watch(selectedWorkspaceClientProvider)),
);

/// What is on hand, a page at a time, for the filters chosen.
final stockOnHandWalkProvider = NotifierProvider.autoDispose
    .family<StockWalk<StockOnHandRow>, StockWalkState<StockOnHandRow>, StockFilters>(
      (filters) => StockWalk<StockOnHandRow>(
        (ref) {
          final queries = ref.read(stockQueriesProvider);
          return (after) => readOnHand(
            (cursor) => queries.onHandPage(
              filters.workspaceId,
              itemId: filters.itemId,
              locationId: filters.locationId,
              after: cursor,
            ),
            after,
          );
        },
      ),
      name: 'stockOnHandWalkProvider',
    );

/// The movements, newest first, a page at a time, for the filters chosen.
final stockMovementsWalkProvider = NotifierProvider.autoDispose
    .family<StockWalk<StockMovementRow>, StockWalkState<StockMovementRow>, StockFilters>(
      (filters) => StockWalk<StockMovementRow>(
        (ref) {
          final queries = ref.read(stockQueriesProvider);
          return (after) => queries.movementsPage(
            filters.workspaceId,
            itemId: filters.itemId,
            locationId: filters.locationId,
            after: after,
          );
        },
      ),
      name: 'stockMovementsWalkProvider',
    );

/// #4293 -- the character shown between the levels of a place address
/// (`stock.address_separator`); the registry default while the settings load.
final stockAddressSeparatorProvider = Provider<String>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  return settings != null && settings.definitions.containsKey('stock.address_separator')
      ? settings.read<String>('stock.address_separator')
      : SettingDefaults.stockAddressSeparator;
});

/// #4365 -- whether the business sells by weight (`stock.weighed_goods`): a new item is proposed in kilograms.
final stockWeighedGoodsProvider = Provider<bool>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  return settings != null && settings.definitions.containsKey('stock.weighed_goods')
      ? settings.read<bool>('stock.weighed_goods')
      : SettingDefaults.stockWeighedGoods;
});

/// The places of a business, for the place filter.
final stockPlacesProvider = FutureProvider.autoDispose
    .family<List<StockPlace>, String>(
      (ref, workspaceId) => ref.watch(stockQueriesProvider).places(workspaceId),
      retry: (_, _) => null,
      name: 'stockPlacesProvider',
    );

/// The stock items of a business, for the item filter.
final stockItemsProvider = FutureProvider.autoDispose
    .family<List<StockItem>, String>(
      (ref, workspaceId) => ref.watch(stockQueriesProvider).items(workspaceId),
      name: 'stockItemsProvider',
      retry: (_, _) => null,
    );

/// One movement by its address, or null when there is none.
final stockMovementProvider = FutureProvider.autoDispose
    .family<StockMovementRow?, ({String workspaceId, String id})>(
      (ref, key) =>
          ref.watch(stockQueriesProvider).movement(key.workspaceId, key.id),
      retry: (_, _) => null,
      name: 'stockMovementProvider',
    );

/// #4169 -- the stock configuration of the selected business: what is read to
/// edit, and the guarded saves. The Demo and the tests replace it.
final stockConfigCommandsProvider = Provider<StockConfigCommands>(
  (ref) => SupabaseStockConfigCommands(ref.watch(selectedWorkspaceClientProvider)),
);

/// What the selected business has on sale at its till: read, and changed together. The Demo and the tests replace it.
final itemsOnSaleProvider = Provider<ItemsOnSale>((ref) => SupabaseItemsOnSale(ref.watch(selectedWorkspaceClientProvider)));

/// #4521 -- the reader of what a supplier's article says for a purchase: the one door an order line reads the terms through. The Demo and
/// the tests replace it.
final supplierTermsReaderProvider = Provider<SupplierTermsReader>(
  (ref) => SupabaseSupplierTermsReader(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4293 -- the product and place registry of the selected business. The Demo and the tests
/// replace it.
final stockRegistryProvider = Provider<StockRegistry>(
  (ref) => SupabaseStockRegistry(ref.watch(selectedWorkspaceClientProvider)),
);

/// The registry of stocked items, a page at a time, under the place or the "no home" filter chosen (#4401: the one
/// stock walk).
final stockRegistryWalkProvider = NotifierProvider.autoDispose
    .family<StockWalk<StockRegistryRow>, StockWalkState<StockRegistryRow>, ({String workspaceId, String? placeId, bool noHome})>(
      (filter) => StockWalk<StockRegistryRow>(
        (ref) {
          final registry = ref.read(stockRegistryProvider);
          return (after) => registry.page(filter.workspaceId, placeId: filter.placeId, noHome: filter.noHome, after: after);
        },
      ),
      name: 'stockRegistryWalkProvider',
    );

/// #4294 -- what is low and what to order, for the selected business. The Demo and the tests
/// replace it.
final stockReorderProvider = Provider<StockReorder>(
  (ref) => SupabaseStockReorder(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4294 -- what is low, for the list; read again on a refresh or after a draft was made.
final stockLowProvider = FutureProvider.autoDispose.family<List<StockLowRow>, String>(
  (ref, workspaceId) => ref.watch(stockReorderProvider).low(workspaceId),
  retry: (_, _) => null,
  name: 'stockLowProvider',
);

/// #4294 -- the reorder points of the business, for the points list.
final stockReorderPointsProvider = FutureProvider.autoDispose.family<List<StockReorderPoint>, String>(
  (ref, workspaceId) => ref.watch(stockReorderProvider).points(workspaceId),
  retry: (_, _) => null,
  name: 'stockReorderPointsProvider',
);

/// #4294 -- what to order, by supplier, with invented suppliers while the app is filmed: an order names its supplier by id.
final stockReplenishmentProvider = FutureProvider.autoDispose.family<ReplenishmentList, String>(
  (ref, workspaceId) => shownWithSuppliers(
    ref,
    workspaceId,
    ref.watch(stockReorderProvider).replenishment(workspaceId),
    recordingReplenishment,
  ),
  name: 'stockReplenishmentProvider',
  retry: (_, _) => null,
);

/// #4361 -- the item groups of the selected business (the Demo keeps its own in memory).
final itemGroupsProvider = Provider<ItemGroups>(
  (ref) => SupabaseItemGroups(ref.watch(selectedWorkspaceClientProvider)),
);

/// The item groups when the business has them on, else null: what an item's editor reads to mark an own value.
ItemGroups? itemGroupsIfOn(WidgetRef ref) =>
    ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockItemGroups) ? ref.read(itemGroupsProvider) : null;

/// #4523 -- what the labels of the items print (the Demo answers from its own items).
final stockLabelsProvider = Provider<StockLabels>((ref) => SupabaseStockLabels(ref.watch(selectedWorkspaceClientProvider)));

/// #4523 -- the same read composed from the item groups, the stock settings and the catalogue: what an installation
/// that answers from memory (the Demo) reads its labels through.
final portStockLabelsProvider = Provider<StockLabels>(
  (ref) => PortStockLabels(ref.watch(itemGroupsProvider), ref.watch(stockConfigCommandsProvider), (_) async => {
    for (final s in await ref.read(allServicesProvider.future)) s.id: (name: s.name, priceCents: s.priceCents),
  }),
);

/// #4361 -- the groups of [workspaceId], for the screens.
final itemGroupListProvider = FutureProvider.autoDispose.family<List<ItemGroup>, String>(
  (ref, workspaceId) => ref.watch(itemGroupsProvider).groups(workspaceId),
  name: 'itemGroupListProvider',
);

/// #4359 -- what a scanned code names, for the selected workspace (the Demo answers from its own ledger).
final stockCodeResolverProvider = Provider<StockCodeResolver>(
  (ref) => SupabaseStockCodeResolver(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4359 -- whether a goods sheet listens to a scanner in keyboard mode: the `stockScanning` feature of the
/// business. The app wires it to the feature; a test or the Demo can switch it.
final stockScanningProvider = Provider<bool>((ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockScanning));

/// #4363 -- the tags of the selected workspace's stock (the Demo keeps its own in memory).
final stockTagsStoreProvider = Provider<StockTags>(
  (ref) => SupabaseStockTags(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4363 -- whether tags (RFID/NFC) are used: the `stockTags` feature of the business. The tag sheets and the
/// NFC button show only with it on.
final stockTagsProvider = Provider<bool>((ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockTags));

/// #4359 -- whether a repeated scan adds one (the default) or asks for the quantity: the business's
/// `stock.repeated_scan` setting (`add_one` | `ask_quantity`).
final stockScanAddsOneProvider = Provider<bool>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  final value = settings != null && settings.definitions.containsKey('stock.repeated_scan')
      ? settings.read<String>('stock.repeated_scan')
      : SettingDefaults.stockRepeatedScan;
  return value != 'ask_quantity';
});

/// #4173 -- the trace of goods to their documents and the operational value, for the selected
/// business. The Demo and the tests replace it.
final stockTraceReaderProvider = Provider<StockTraceReader>(
  (ref) => SupabaseStockTrace(ref.watch(selectedWorkspaceClientProvider)),
);

/// The goods put away against one document (`order`, `bill` or `payment`), a keyset page at a time (#4401: the one
/// stock walk).
final stockDocumentGoodsWalkProvider = NotifierProvider.autoDispose
    .family<StockWalk<DocumentGoodsRow>, StockWalkState<DocumentGoodsRow>, ({String workspaceId, String kind, String id})>(
      (document) => StockWalk<DocumentGoodsRow>(
        (ref) {
          final reader = ref.read(stockTraceReaderProvider);
          return (after) => reader.documentGoods(document.workspaceId, document.kind, document.id, after: after);
        },
      ),
    );

/// #4432 -- the whole chain of a lot or a piece (0923).
final stockTraceChainReaderProvider = Provider<StockTraceChainReader>(
  (ref) => SupabaseStockTraceChain(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4432 -- the chain of the lot (or, without a lot, the pieces) a movement belongs to.
/// The subject is exactly one of a movement, a lot, a piece or a sold line (#4436). While the app is filmed, the
/// deliveries name invented suppliers.
final stockMovementChainProvider = FutureProvider.autoDispose
    .family<TraceChain, ({String workspaceId, String? movementId, String? lotId, String? pieceId, String? counterLineId})>(
  (ref, key) => shownWithSupplierNames(
    ref,
    key.workspaceId,
    ref
        .watch(stockTraceChainReaderProvider)
        .chain(key.workspaceId, movementId: key.movementId, lotId: key.lotId, pieceId: key.pieceId, counterLineId: key.counterLineId),
    recordingStockChain,
  ),
  retry: (_, _) => null,
  name: 'stockMovementChainProvider',
);

/// #4436 -- what carries a track ID (0940), for the selected business. The Demo and the tests replace it.
final stockTrackFinderProvider = Provider<StockTrackFinder>(
  (ref) => SupabaseStockTrackFind(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4436 -- the answer for one code typed or scanned.
final stockTrackFindProvider = FutureProvider.autoDispose.family<TrackFindAnswer, ({String workspaceId, String code})>(
  (ref, key) => ref.watch(stockTrackFinderProvider).find(key.workspaceId, key.code),
  retry: (_, _) => null,
  name: 'stockTrackFindProvider',
);

/// #4173 -- the trace of one movement, its order from an invented supplier while the app is filmed.
final stockTraceProvider = FutureProvider.autoDispose.family<StockTraceAnswer, ({String workspaceId, String movementId})>(
  (ref, key) => shownWithSupplierNames(
    ref,
    key.workspaceId,
    ref.watch(stockTraceReaderProvider).trace(key.workspaceId, key.movementId),
    recordingStockTrace,
  ),
  retry: (_, _) => null,
  name: 'stockTraceProvider',
);

/// #4173 -- the operational value on hand now, for a reader who may see what goods cost.
final stockValuationProvider = FutureProvider.autoDispose.family<StockValuation, String>(
  (ref, workspaceId) => ref.watch(stockTraceReaderProvider).valuation(workspaceId),
  name: 'stockValuationProvider',
  retry: (_, _) => null,
);

/// #4870 -- the reads of the goods ledger (what is on hand, the movements, the stock's value): a sheet that moves goods
/// asks them again when it moved some, so no page shows the quantities from before the move.
final List<ProviderOrFamily> stockLedgerReads = [stockOnHandWalkProvider, stockMovementsWalkProvider, stockValuationProvider];

/// #4171 -- receiving a delivery into stock: the put-away commands of the
/// selected business. The Demo and the tests replace it.
final stockReceivingCommandsProvider = Provider<StockReceivingCommands>(
  (ref) => SupabaseStockReceivingCommands(ref.watch(selectedWorkspaceClientProvider)),
);

/// What was put away of the deliveries of one order, read again after each
/// put-away.
final orderPutAwayProvider = FutureProvider.autoDispose
    .family<List<ReceiptAllocation>, ({String workspaceId, String orderId})>(
      (ref, key) {
        // read again when the deliveries are (a delivery recorded with its put-away)
        ref.watch(purchaseOrderReceiptsProvider(key.workspaceId));
        return ref.watch(stockReceivingCommandsProvider).allocationsOfOrder(key.workspaceId, key.orderId);
      },
      retry: (_, _) => null,
      name: 'orderPutAwayProvider',
    );

/// #4170 -- the stock commands of the selected business: transfers, take-out,
/// and the transfers still on their way. The Demo and the tests replace it.
final stockOperationsProvider = Provider<StockOperations>(
  (ref) => SupabaseStockOperations(ref.watch(selectedWorkspaceClientProvider)),
);

/// The transfers of a business that are not fully received.
final openTransfersProvider = FutureProvider.autoDispose
    .family<List<StockTransfer>, String>(
      (ref, workspaceId) => ref.watch(stockOperationsProvider).openTransfers(workspaceId),
      retry: (_, _) => null,
      name: 'openTransfersProvider',
    );

/// Every place of a business with its kind and the place it is inside, for
/// the sheets that choose where goods come from and go to.
final stockPlaceConfigsProvider = FutureProvider.autoDispose
    .family<List<StockPlaceConfig>, String>(
      (ref, workspaceId) => ref.watch(stockConfigCommandsProvider).places(workspaceId),
      retry: (_, _) => null,
      name: 'stockPlaceConfigsProvider',
    );

/// What a stock sheet chooses from: the items, the places and the character
/// between the levels of an address.
typedef StockSheetChoices = ({List<StockItem> items, List<StockPlaceConfig> places, String separator});

/// The items and places of a business, read together (neither waits for the
/// other); the first read that failed is the failure.
final stockSheetChoicesProvider = FutureProvider.autoDispose
    .family<StockSheetChoices, String>(
      (ref, workspaceId) async {
        final separator = ref.watch(stockAddressSeparatorProvider);
        try {
          final (items, places) = await (
            ref.watch(stockItemsProvider(workspaceId).future),
            ref.watch(stockPlaceConfigsProvider(workspaceId).future),
          ).wait;
          return (items: items, places: places, separator: separator);
        } on ParallelWaitError<(List<StockItem>?, List<StockPlaceConfig>?), (async.AsyncError?, async.AsyncError?)> catch (e, st) {
          // the read's own failure is carried on unchanged
          final failed = e.errors.$1 ?? e.errors.$2;
          if (failed == null) Error.throwWithStackTrace(e, st);
          Error.throwWithStackTrace(failed.error, failed.stackTrace);
        }
      },
      retry: (_, _) => null,
      name: 'stockSheetChoicesProvider',
    );

/// #4172 -- the returns, corrections and counts of the selected business. The
/// Demo and the tests replace it.
final stockReversalsProvider = Provider<StockReversals>(
  (ref) => SupabaseStockReversals(ref.watch(selectedWorkspaceClientProvider)),
);

/// What a movement still allows to be reversed (null while no movement is named).
final stockReversibleProvider = FutureProvider.autoDispose
    .family<StockReversible?, ({String workspaceId, String movementId})>(
      (ref, key) async => (await ref.watch(stockReversalsProvider).reversible(key.workspaceId, [key.movementId]))[key.movementId],
      retry: (_, _) => null,
      name: 'stockReversibleProvider',
    );

/// What was written about the goods that came back of a movement, and about its own when it is a return, by the movement.
final stockReturnNotesProvider = FutureProvider.autoDispose
    .family<Map<String, String>, ({String workspaceId, String movementId})>(
      (ref, key) => ref.watch(stockReversalsProvider).notes(key.workspaceId, key.movementId),
      retry: (_, _) => null,
      name: 'stockReturnNotesProvider',
    );

/// The counts of a business, newest first.
final stockCountsProvider = FutureProvider.autoDispose
    .family<List<StockCountRow>, String>(
      (ref, workspaceId) => ref.watch(stockReversalsProvider).counts(workspaceId),
      retry: (_, _) => null,
      name: 'stockCountsProvider',
    );

/// #4350 -- the creation of a new service from the Stock page, wired by the app (the stock never imports
/// the money feature); null where nothing is wired, which offers no "new item".
final stockServiceCreatorProvider = Provider<StockServiceCreator?>((ref) => null);

/// #4434 -- "where is it": the port, and one answer for an item (and a lot), now or as of a date.
final stockWhereIsProvider = Provider<StockWhereIs>((ref) => SupabaseStockWhereIs(ref.watch(selectedWorkspaceClientProvider)));

/// What to look at: an item, perhaps one of its lots, now (no date) or at [at].
typedef _WhereIsQuery = ({String workspaceId, String itemId, String? lotId, DateTime? at});

final stockWhereIsAnswerProvider = FutureProvider.autoDispose.family<WhereIsAnswer, _WhereIsQuery>(
  (ref, q) => ref.watch(stockWhereIsProvider).whereIs(q.workspaceId, q.itemId, lotId: q.lotId, at: q.at),
  name: 'stockWhereIsAnswerProvider',
);

/// #4431 -- the expiry report of the selected business, read from the server (the Demo answers from its own lots).
final stockExpiryProvider = Provider<StockExpiry>((ref) => SupabaseStockExpiry(ref.watch(selectedWorkspaceClientProvider)));

/// #4431 -- the expiry report of one question, read again when the question changes.
final stockExpiryReportProvider = FutureProvider.autoDispose.family<ExpiryReport, ({String workspaceId, ExpiryQuery query})>(
  (ref, key) => ref.watch(stockExpiryProvider).report(key.workspaceId, key.query),
  retry: (_, _) => null,
  name: 'stockExpiryReportProvider',
);

/// #4431 -- the printing of the expiry report through the report engine, wired by the app (the stock never imports the money
/// feature); null where nothing is wired, which offers no print.
final stockExpiryPrinterProvider = Provider<StockExpiryPrinter?>((ref) => null);

/// #4364 -- whether bulk reading is on (`stockTagReads`): the counts and the moves offer "Read many tags".
final stockTagReadsProvider = Provider<bool>((ref) => ref.watch(stockTagsProvider) && ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockTagReads));

/// #4364 -- the most different tags one bulk read keeps (`stock.tag_read_max_tags`); the registry default while the settings load.
final stockTagReadMaxProvider = Provider<int>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  return settings != null && settings.definitions.containsKey('stock.tag_read_max_tags')
      ? settings.read<int>('stock.tag_read_max_tags')
      : SettingDefaults.stockTagReadMaxTags;
});

/// #4435 -- the handling units of the selected business, read and acted on through the server (the Demo answers from its own ledger).
final stockHandlingUnitsProvider = Provider<StockHandlingUnits>((ref) => SupabaseStockHandlingUnits(ref.watch(selectedWorkspaceClientProvider)));

/// #4435 -- the open units of one business, at one place or everywhere, read again after a command.
final handlingUnitListProvider = FutureProvider.autoDispose.family<HandlingUnitPage, ({String workspaceId, String? locationId})>(
  (ref, key) => ref.watch(stockHandlingUnitsProvider).page(key.workspaceId, locationId: key.locationId),
  retry: (_, _) => null,
  name: 'handlingUnitListProvider',
);

/// #4435 -- one unit with its content.
final handlingUnitProvider = FutureProvider.autoDispose.family<HandlingUnitDetail?, ({String workspaceId, String unitId})>(
  (ref, key) => ref.watch(stockHandlingUnitsProvider).unit(key.workspaceId, key.unitId),
  retry: (_, _) => null,
  name: 'handlingUnitProvider',
);
