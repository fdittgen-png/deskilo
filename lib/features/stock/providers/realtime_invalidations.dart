// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the stock feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart. None of these tables is on the change
// feed: the entries serve this app's own writes (savedTo).
import '../../../core/realtime/invalidation_registry.dart';
import 'stock_item_providers.dart';
import 'stock_providers.dart' show stockReplenishmentProvider;

/// The reads of the stock feature that show each table.
final stockInvalidations = [
  InvalidationContribution(const ['supplier_item_mappings'], [stockItemMappingsProvider, stockReplenishmentProvider]),
];
