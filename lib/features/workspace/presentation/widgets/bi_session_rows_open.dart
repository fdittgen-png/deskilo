// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What opens the rows behind a figure of the classes: the figure itself, its button, and a row of its cut.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_classes.dart';
import '../../domain/kpi_session_sales.dart';
import '../../providers/bi_teacher_names.dart';
import '../../providers/session_rows_providers.dart' show SessionRowsQuestion;
import 'bi_module_section.dart' show biModuleViews;
import 'bi_session_rows.dart';
import 'bi_toolbar.dart' show biPeriodLabel;

/// Whether the figure [moduleId] has rows of its own to open.
bool biHasSessionRows(String moduleId) => heldKpiIds.contains(moduleId) || isSessionSalesKpi(moduleId);

/// What the rows of the group [key] are narrowed to on a page that asks [query]; null when the server has no one filter
/// for it, because the page is narrowed by something else already.
BiFigureFilter? _rowsFilterOf(BiQueryContext query, String key) {
  final by = query.groupBy, on = query.filter;
  if (by == null) return null;
  return on == null || (on.by == by && on.value == key) ? (by: by, value: key) : null;
}

/// What [row] of [result] opens, the whole or a group: the classes, documents or payments it is made of. Null for a
/// figure of another kind, for one that has no number, and for a group beside another filter.
VoidCallback? sessionRowsOpener(
  BuildContext context,
  String? workspaceId,
  String moduleId,
  BiQueryContext query,
  BiResult result,
  BiRow row,
) {
  if (workspaceId == null || !biHasSessionRows(moduleId) || row.current.unknown) return null;
  final filter = row.isTotal ? query.filter : _rowsFilterOf(query, row.key);
  if (!row.isTotal && filter == null) return null;
  final names = biModuleViews[moduleId]!.rowLabel;
  final word = row.isTotal ? null : names(row, context.l10n, appFormatOf(context).locale);
  final question = (
    workspaceId: workspaceId,
    metricId: moduleId,
    period: result.period,
    filter: filter,
    currency: result.currency,
  );
  return () => showTask<void>(
    context,
    size: TaskSize.standard,
    builder: (_) => BiFigureRows(
      question: question,
      row: row.isTotal ? null : word ?? row.label,
      teacher: word == null && filter?.by == biTeacherDimension ? filter?.value : null,
    ),
  );
}

/// The button under a figure that opens its rows, and why its groups do not open theirs ([oneFilter]).
class BiSessionRowsButton extends StatelessWidget {
  const BiSessionRowsButton({super.key, required this.moduleId, required this.onPressed, required this.oneFilter});

  final String moduleId;
  final VoidCallback onPressed;

  /// Whether some group opens nothing, because the page is narrowed by something else.
  final bool oneFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (oneFilter)
          Text(
            l10n.sessionRowsOneFilter,
            key: const ValueKey('bi-rows-one-filter'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        TextButton.icon(
          key: ValueKey('bi-session-rows-$moduleId'),
          icon: const Icon(Icons.list_alt),
          label: Text(l10n.sessionRowsShow),
          onPressed: onPressed,
        ),
      ],
    );
  }
}

/// The group the open rows are of, and their period. A teacher is named as the pages name them at this moment, also when
/// filming begins while the rows stand open.
class _RowsTitle extends ConsumerWidget {
  const _RowsTitle({required this.workspaceId, required this.period, required this.row, required this.teacher});

  final String workspaceId;
  final BiPeriod period;

  /// The name of the group; null for the whole.
  final String? row;

  /// The id of the teacher [row] names; null when it names none.
  final String? teacher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = row, id = teacher;
    final shown = name == null || id == null
        ? name
        : switch (ref.watch(biTeacherNamesShownProvider(workspaceId)).settledRead) {
            AsyncData(value: final invent) => invent == null ? name : invent(id, name),
            _ => null,
          };
    return Text(
      [?shown, biPeriodLabel(period, context.l10n, appFormatOf(context).locale)].join(' · '),
      key: const ValueKey('bi-figure-rows-title'),
      style: Theme.of(context).textTheme.titleMedium,
    );
  }
}

/// The rows behind one figure as they open beside the page: the whole's, or those of its group [row].
@visibleForTesting
class BiFigureRows extends StatelessWidget {
  const BiFigureRows({super.key, required this.question, this.row, this.teacher});

  final SessionRowsQuestion question;

  /// The name of the group; null for the whole.
  final String? row;

  /// The id of the teacher [row] names; null when it names none, or a word of the app.
  final String? teacher;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey('bi-figure-rows'),
    padding: AppSpacing.mdAll,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RowsTitle(workspaceId: question.workspaceId, period: question.period, row: row, teacher: teacher),
        BiSessionRows(question: question),
      ],
    ),
  );
}
