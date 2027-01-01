// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the stock feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart. Of these tables only `services` is on
// the change feed: the other entries serve this app's own writes (savedTo).
import '../../../core/realtime/invalidation_registry.dart';
import '../application/stock_opening_read.dart';
import 'item_composition_providers.dart';
import 'stock_item_providers.dart';
import 'stock_providers.dart' show stockItemsProvider, stockLedgerReads, stockRegistryWalkProvider, stockReplenishmentProvider, stockReturnNotesProvider, stockReversibleProvider;

/// The reads of the stock feature that show each table.
final stockInvalidations = [
  InvalidationContribution(const ['supplier_item_mappings'], [stockItemMappingsProvider, stockReplenishmentProvider]),
  InvalidationContribution(const ['stock_movements'], [
    ...stockLedgerReads,
    stockReversibleProvider, // what came back of a movement, and whether it is sent again
    stockReturnNotesProvider, // in which condition
    stockRegistryWalkProvider,
    stockOpeningProvider,
    stockOpeningOfferProvider,
    itemCompositionListProvider, // how many can still be made
  ]),
  InvalidationContribution(const ['item_compositions'], [itemCompositionListProvider]),
  // An item is a service that is kept in stock: a new one has never moved, so its opening stock can be entered.
  InvalidationContribution(const ['services'], [stockItemsProvider, stockOpeningOfferProvider]),
  // The list of items shows the barcodes. It starts again at its first page, so not with every change of a service that
  // the change feed tells: whoever makes or removes items names this table too.
  // So does the form for goods after its save, whose uses, sizes and group stand on the item's page.
  InvalidationContribution(const ['item_codes'], [
    stockRegistryWalkProvider, stockItemSettingsProvider, stockItemVariantsProvider, stockItemGroupNameProvider,
    // a group made since the page was opened has its name there too
    stockItemGroupListProvider,
  ]),
];
