// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../domain/own_price_groups.dart';

/// A member's prices in their three groups, as the agreement prints them: what is owed every month, what is paid only when
/// used, with its unit, and what is included. A group without a row leaves its heading out.
class OwnPriceList extends StatelessWidget {
  const OwnPriceList(this.groups, {super.key});

  final OwnPriceGroups groups;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(groups.basis, key: const ValueKey('own-prices-basis'), style: small),
      if (groups.discount.isNotEmpty) Text(groups.discount, key: const ValueKey('own-prices-discount'), style: small),
      for (final (id, heading, rows) in [
        ('monthly', l10n.ownPricesEveryMonth, groups.monthly),
        ('use', l10n.ownPricesOnUse, groups.onUse),
        ('included', l10n.ownPricesIncluded, groups.included),
      ])
        if (rows.isNotEmpty) _Group(key: ValueKey('own-prices-$id'), heading: heading, rows: rows),
      if (groups.next.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.sm),
        Text(groups.next, key: const ValueKey('negotiation-next')),
      ],
    ]);
  }
}

/// One group: its heading and its rows, the amount at the end of the row.
class _Group extends StatelessWidget {
  const _Group({super.key, required this.heading, required this.rows});

  final String heading;
  final List<OwnPriceRow> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: AppSpacing.md),
      Semantics(header: true, child: Text(heading, style: theme.textTheme.titleSmall?.strong)),
      for (final row in rows)
        Padding(
          key: ValueKey('own-price-${row.id}'),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          // a Wrap: with large text the amount goes below its label and stays on one line
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(row.label),
                if (row.when.isNotEmpty)
                  Text(row.when,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ]),
              if (row.amount.isNotEmpty) Text(row.amount, style: theme.textTheme.titleSmall),
            ],
          ),
        ),
    ]);
  }
}
