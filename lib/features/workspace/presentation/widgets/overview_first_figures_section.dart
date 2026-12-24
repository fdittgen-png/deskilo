// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the Overview: the four the kind of business reads first, two or four in a row, and every other one
// under "More figures", which is closed until the reader opens it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../domain/bi_modules.dart';
import '../../domain/overview_kind_figures.dart';
import '../../providers/overview_first_figures.dart';
import 'bi_module_section.dart';
import 'overview_grouped_figures.dart';
import 'overview_indicator_tile.dart';

/// The narrowest one of the first figures is drawn.
// content-fit: four stand in a row on a tablet beside the navigation, two on a phone
const double _firstTileMinWidth = 150;

/// The first figures of [modules] and the others below them. A figure the person pinned is not among [modules]: it
/// stands above.
class OverviewFirstFiguresSection extends ConsumerWidget {
  const OverviewFirstFiguresSection({super.key, required this.workspaceId, required this.modules});

  final String workspaceId;
  final List<BiModule> modules;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:first, :reading) = watchFirstFigures(ref, workspaceId, modules);
    final rest = [for (final m in modules) if (!first.contains(m)) m];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reading || first.isNotEmpty)
          _FirstGrid(
            children: [
              // one read decides whether the next figure moves up, so all four appear together and none moves later
              if (reading)
                for (var i = 0; i < overviewFirstCount; i++) _ReadingTile(module: first.elementAtOrNull(i), place: i)
              else
                for (final m in first) OverviewIndicatorTile(workspaceId: workspaceId, module: m),
            ],
          ),
        if (!reading && rest.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('overview-more'),
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            title: Text(context.l10n.overviewMoreFigures),
            children: [_OtherFigures(workspaceId: workspaceId, modules: rest)],
          ),
      ],
    );
  }
}

/// The first figures side by side: four in a row where they fit, else two; never three and one.
class _FirstGrid extends StatelessWidget {
  const _FirstGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = dashboardColumns(width, minTileWidth: _firstTileMinWidth);
      return DashboardGrid(
        key: const ValueKey('overview-first'),
        minTileWidth: columns == 3 ? dashboardTileWidth(width, 2, 1) : _firstTileMinWidth,
        children: children,
      );
    },
  );
}

/// The place of a figure while the first ones are read: its name when it is known already, and no number.
class _ReadingTile extends StatelessWidget {
  const _ReadingTile({required this.module, required this.place});

  final BiModule? module;
  final int place;

  @override
  Widget build(BuildContext context) => KpiTile(
    key: ValueKey('overview-first-reading-$place'),
    label: switch (module) {
      final m? => biModuleViews[m.id]!.title(context.l10n),
      null => '',
    },
    figure: '…',
    note: context.l10n.overviewThisMonth,
  );
}

/// The other figures, in their groups; read only once the reader opened them. One the server does not know yet is left
/// out.
class _OtherFigures extends ConsumerWidget {
  const _OtherFigures({required this.workspaceId, required this.modules});

  final String workspaceId;
  final List<BiModule> modules;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: OverviewGroupedFigures(
      workspaceId: workspaceId,
      modules: [
        for (final m in modules)
          if (watchFigureStand(ref, workspaceId, m) != FigureStand.notThere) m,
      ],
    ),
  );
}
