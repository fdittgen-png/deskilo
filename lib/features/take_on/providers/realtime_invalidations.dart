// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the feature take_on caches, by table. Composed in lib/app/realtime_invalidations.dart. The table is not on the
// change feed: the entry serves this app's own writes (savedTo).
import '../../../core/realtime/invalidation_registry.dart';
import 'take_on_providers.dart';

/// The reads of the feature that show each table.
final takeOnInvalidations = [
  InvalidationContribution(const ['take_on_batches'], [takeOnBatchesProvider]),
];
