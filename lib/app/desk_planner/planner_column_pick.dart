// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4837 -- which of the planner's columns (rooms or practitioners) the week shows. A week of every column that does not fit
// the width shows one column at a time, never cells too narrow to read: the one with the most classes shown by default, any
// other from the strip above the grid, or all of them on request (`col=all`, then scrolled sideways). The column kept is named by its id in the address
// (`col=<id>`, `col=online` for the classes given online), so a tap, a drag and a drop land on the column they always did.
import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/edge_fade_scroll.dart';
import '../../features/sessions/domain/session_plan.dart';
import 'desk_planner_grid.dart';

/// The address word for every column.
@visibleForTesting
const String plannerAllColumns = 'all';

/// The address word for the column of the classes given online.
@visibleForTesting
const String plannerOnlineColumn = 'online';

/// The address word of [column].
String _word(PlanColumn column) => column.id ?? plannerOnlineColumn;

/// The columns the grid shows of [all]: those [focus] names ([plannerAllColumns], or one column's word), else all of them when
/// the week [fits], else the one with the most classes [held] (by column word), the first of equals.
@visibleForTesting
List<PlanColumn> plannerShownColumns(List<PlanColumn> all, String? focus, {required bool fits, Map<String, int> held = const {}}) {
  if (all.length < 2 || focus == plannerAllColumns) return all;
  final named = all.where((c) => _word(c) == focus).toList();
  if (named.isNotEmpty) return named;
  if (fits) return all;
  var best = all.first;
  for (final c in all) {
    if ((held[_word(c)] ?? 0) > (held[_word(best)] ?? 0)) best = c;
  }
  return [best];
}

/// How many of [sessions] stand in each column (by its word), as [source] places them.
Map<String, int> plannerColumnLoad(Iterable<PlannedSession> sessions, PlanColumnSource source) {
  final load = <String, int>{};
  for (final s in sessions) {
    final word = planColumnIdOf(source, s) ?? plannerOnlineColumn;
    load[word] = (load[word] ?? 0) + 1;
  }
  return load;
}

/// The grid of the columns [plannerShownColumns] keeps at the width given, under the strip that picks them.
class PlannerColumnsBoard extends StatelessWidget {
  const PlannerColumnsBoard({
    super.key,
    required this.columns,
    required this.focus,
    required this.days,
    required this.load,
    required this.grid,
    required this.onPick,
  });

  final List<PlanColumn> columns;
  final String? focus;

  /// How many days the grid shows.
  final int days;

  /// The classes shown per column word ([plannerColumnLoad]).
  final Map<String, int> load;
  final Widget Function(List<PlanColumn> shown) grid;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final shown = plannerShownColumns(columns, focus, fits: DeskPlannerGrid.fits(box.maxWidth, days, columns.length), held: load);
      if (columns.length < 2) return grid(shown);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlannerColumnPick(columns: columns, shown: shown, onPick: onPick),
          Expanded(child: grid(shown)),
        ],
      );
    },
  );
}

/// The strip of the columns above the grid: All, then each column, the shown one(s) selected.
@visibleForTesting
class PlannerColumnPick extends StatelessWidget {
  const PlannerColumnPick({super.key, required this.columns, required this.shown, required this.onPick});

  final List<PlanColumn> columns;
  final List<PlanColumn> shown;

  /// Called with [plannerAllColumns] or a column's word.
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final all = shown.length == columns.length;
    return EdgeFadeScroll(
      key: const ValueKey('planner-columns'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      child: Row(
        children: [
          ChoiceChip(
            key: const ValueKey('planner-col-all'),
            label: Text(l10n.sessionPlannerAllColumns),
            selected: all,
            onSelected: (_) => onPick(plannerAllColumns),
          ),
          for (final c in columns) ...[
            const SizedBox(width: AppSpacing.sm),
            ChoiceChip(
              key: ValueKey('planner-col-${_word(c)}'),
              label: Text(c.online ? l10n.sessionPlannerOnline : c.name),
              selected: !all && shown.contains(c),
              onSelected: (_) => onPick(_word(c)),
            ),
          ],
        ],
      ),
    );
  }
}
