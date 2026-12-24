// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the Overview in their groups: People, Capacity, Sales, Purchases and Cash.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_modules.dart';
import 'overview_indicator_tile.dart';

/// The groups of the key indicators, in their order.
enum OverviewGroup { people, capacity, sales, purchases, cash }

/// The group [module] is shown in.
OverviewGroup overviewGroupOf(BiModule module) => switch (module) {
  BiModule(area: BiArea.people) => OverviewGroup.people,
  BiModule(area: BiArea.capacity) => OverviewGroup.capacity,
  BiModule(area: BiArea.treasury) => OverviewGroup.cash,
  BiModule(id: 'finance.invoiced' || 'finance.collected') =>
    OverviewGroup.sales,
  BiModule(:final id) when id.startsWith('sales.') => OverviewGroup.sales,
  _ => OverviewGroup.purchases,
};

/// The heading of a group.
String _groupLabel(AppLocalizations l10n, OverviewGroup g) => switch (g) {
  OverviewGroup.people => l10n.overviewGroupPeople,
  OverviewGroup.capacity => l10n.overviewGroupCapacity,
  OverviewGroup.sales => l10n.bookReportJournalSales,
  OverviewGroup.purchases => l10n.overviewGroupPurchases,
  OverviewGroup.cash => l10n.overviewGroupCash,
};


/// The tiles of [modules], each in its group.
class OverviewGroupedFigures extends StatelessWidget {
  const OverviewGroupedFigures({super.key, required this.workspaceId, required this.modules});

  final String workspaceId;
  final List<BiModule> modules;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final group in OverviewGroup.values)
        if (modules.where((m) => overviewGroupOf(m) == group).toList()
            case final inGroup when inGroup.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text(
              _groupLabel(context.l10n, group),
              key: ValueKey('overview-group-${group.name}'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          DashboardGrid(
            key: ValueKey('overview-grid-${group.name}'),
            minTileWidth: kpiTileMinWidth,
            children: [
              for (final m in inGroup)
                OverviewIndicatorTile(workspaceId: workspaceId, module: m),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
    ],
  );
}
