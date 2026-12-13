// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4916 -- the places' own prices that /billing lists, read from the plan and
// composed here where both features are: money never imports the plan.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/navigation/routes.dart';
import '../features/money/presentation/widgets/billing_place_prices.dart';
import '../features/plan/domain/floor_plan.dart';
import '../features/plan/domain/level.dart';
import '../features/plan/providers/floor_plan_providers.dart';

/// The places of [plans] booked as a whole with a price, level by level: the
/// level itself, then its rooms, then its tables. A plan still loading adds
/// its level's own price only.
@visibleForTesting
List<PlaceTariff> placeTariffs(Map<Level, FloorPlan?> plans) => [
  for (final MapEntry(key: level, value: plan) in plans.entries) ...[
    if (level.bookableAsWhole && level.priceCents > 0)
      (
        key: 'level-${level.id}',
        name: level.name,
        level: level.name,
        halfDayCents: level.priceCents,
        editAt: Routes.editor,
      ),
    if (plan != null)
      for (final o in plan.offices)
        if (o.bookableAsWhole && o.priceCents > 0)
          (
            key: 'office-${o.id}',
            name: o.name,
            level: level.name,
            halfDayCents: o.priceCents,
            editAt: Routes.editorLevel(level.id),
          ),
    if (plan != null)
      for (final d in plan.desks)
        if (d.bookableAsWhole && d.priceCents > 0)
          (
            key: 'desk-${d.id}',
            name: d.name,
            level: level.name,
            halfDayCents: d.priceCents,
            editAt: Routes.editorLevel(level.id),
          ),
  ],
];

/// Puts the plan's prices in a scope's overrides (featureSheetsFromApp).
final Override billingPlaceTariffsFromPlan = billingPlaceTariffsProvider.overrideWith((ref) {
  final levels =
      ref.watch(levelsProvider).value ??
      const <Level>[]; // empty-ok: no level read yet lists no place, never a wrong price
  return placeTariffs({for (final level in levels) level: ref.watch(floorPlanProvider(level.id)).value});
});
