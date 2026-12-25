// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the stock feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart. Of these tables only `services` is on
// the change feed: the other entries serve this app's own writes (savedTo).
import '../../../core/realtime/invalidation_registry.dart';
import '../application/stock_opening_read.dart';
import 'stock_item_providers.dart';
import 'stock_providers.dart' show stockItemsProvider, stockLedgerReads, stockRegistryWalkProvider, stockReplenishmentProvider;

/// The reads of the stock feature that show each table.
final stockInvalidations = [
  InvalidationContribution(const ['supplier_item_mappings'], [stockItemMappingsProvider, stockReplenishmentProvider]),
  InvalidationContribution(const ['stock_movements'], [
    ...stockLedgerReads,
    stockRegistryWalkProvider,
    stockOpeningProvider,
    stockOpeningOfferProvider,
  ]),
  // An item is a service that is kept in stock: a new one has never moved, so its opening stock can be entered.
  InvalidationContribution(const ['services'], [stockItemsProvider, stockOpeningOfferProvider]),
];
