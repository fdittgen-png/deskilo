// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4916 -- the places' own prices on /billing, read-only: each level, room and
// table booked as a whole, at the price per half day set on its plan (0050,
// 0057). It is the price a booking of the place is charged at, so an invoice's
// line can be checked here; it is changed on the plan, where each row links.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/two_line_row.dart';
import '../../../plan/domain/floor_plan.dart';
import '../../../plan/domain/level.dart';
import '../../../plan/providers/floor_plan_providers.dart';

/// One place with a price of its own: its key, its name, the level it is on,
/// its price per half day and where that price is changed.
typedef PlaceTariff = ({String key, String name, String level, int halfDayCents, String editAt});

/// The places of [plans] booked as a whole with a price, level by level: the
/// level itself, then its rooms, then its tables. A plan still loading adds
/// its level's own price only.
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

/// The read-only list of [placeTariffs] in the business's [currencyCode].
class BillingPlacePrices extends ConsumerWidget {
  const BillingPlacePrices({super.key, required this.currencyCode});

  final String currencyCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currencyCode);
    final levels =
        ref.watch(levelsProvider).value ??
        const <Level>[]; // empty-ok: no level read yet lists no place, never a wrong price
    final tariffs = placeTariffs({for (final level in levels) level: ref.watch(floorPlanProvider(level.id)).value});
    if (tariffs.isEmpty) {
      return Text(l10n.billingPlacePricesNone, key: const ValueKey('billing-place-prices-none'));
    }
    return RowList(
      key: const ValueKey('billing-place-prices'),
      rows: [
        for (final t in tariffs)
          KeyedSubtree(
            key: ValueKey('billing-place-${t.key}'),
            child: TwoLineRow(
              title: l10n.billingPlaceHalfDay(t.name),
              caption: Text(t.level),
              amount: money.formatMinor(t.halfDayCents),
              onTap: null,
              trailing: TextButton.icon(
                key: ValueKey('billing-place-edit-${t.key}'),
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm)),
                onPressed: () => context.push(t.editAt),
                icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                label: Text(l10n.billingPlaceChangeOnPlan),
              ),
            ),
          ),
      ],
    );
  }
}
