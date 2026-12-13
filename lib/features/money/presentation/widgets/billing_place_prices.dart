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
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/two_line_row.dart';

/// One place with a price of its own: its key, its name, the level it is on,
/// its price per half day and where that price is changed.
typedef PlaceTariff = ({String key, String name, String level, int halfDayCents, String editAt});

/// #4916 -- the places with a price of their own, level by level. The
/// composition root (lib/app/billing_place_tariffs.dart) reads them from the
/// plan, so money never imports it; without that wiring, none.
final billingPlaceTariffsProvider = Provider<List<PlaceTariff>>(
  (ref) => const [], // empty-ok: no plan wired lists no place, never a wrong price
);

/// The read-only list of [billingPlaceTariffsProvider] in the business's [currencyCode].
class BillingPlacePrices extends ConsumerWidget {
  const BillingPlacePrices({super.key, required this.currencyCode});

  final String currencyCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currencyCode);
    final tariffs = ref.watch(billingPlaceTariffsProvider);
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
