// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Choosing the one filter on the figures of the classes: by service, room, day of the week, hour or teacher, for the
// whole report, one page or one visual. The values are chosen by name; a teacher is offered to who may see people.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/bi_query.dart' show biTeacherDimension;
import '../../domain/bi_report_definition.dart';
import '../../domain/bi_report_rules.dart';
import '../../domain/kpi_sessions.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/bi_class_names.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/bi_scope_line.dart';
import '../widgets/bi_toolbar.dart' show biDimensionName;

/// Adds the chosen filter, to the whole report or to what is narrower, and answers why it was refused, else null.
typedef BiAddClassFilter = String? Function(BiReportFilter filter, {required bool forReport});

/// Whether one of [visuals] shows a figure this filter narrows.
bool biHasClassFigure(Iterable<BiReportVisual> visuals) => visuals.any(
  (v) => switch (biModuleOf(v.metricId)) {
    final m? => biFilterDimensionsOf(m).length > biDimensionsOf(m).length,
    null => false,
  },
);

/// The button that opens the choice.
class BiAddClassFilterButton extends StatelessWidget {
  const BiAddClassFilterButton({
    super.key,
    required this.id,
    required this.workspaceId,
    required this.onAdd,
    this.offersReport = false,
  });

  /// The key of the button: one stands above the page, one beside each visual.
  final String id;
  final String workspaceId;
  final BiAddClassFilter onAdd;

  /// Whether the person also says if it stands on the page or on the whole report.
  final bool offersReport;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      key: ValueKey(id),
      icon: const Icon(Icons.filter_alt_outlined),
      label: Text(context.l10n.biFilterClasses),
      onPressed: () => _choose(context, workspaceId, onAdd, offersReport: offersReport),
    ),
  );
}

/// Opens the form; a refused filter keeps it open with the reason.
Future<void> _choose(
  BuildContext context,
  String workspaceId,
  BiAddClassFilter onAdd, {
  required bool offersReport,
}) async {
  final l10n = context.l10n;
  final chosen = _Chosen();
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.biFilterClasses,
      submitLabel: l10n.biFilterApply,
      submitKey: const ValueKey('bi-class-filter-apply'),
      onSubmit: () async {
        final value = chosen.value;
        if (value == null) return l10n.biFilterChooseValue;
        return onAdd(BiReportFilter(chosen.of.name, 'eq', value), forReport: chosen.forReport);
      },
      builder: (context, refresh) => [
        _Fields(workspaceId: workspaceId, chosen: chosen, offersReport: offersReport, refresh: refresh),
      ],
    ),
  );
}

/// What the form holds until it is applied.
class _Chosen {
  SessionKpiDimension of = SessionKpiDimension.service;
  String? value;
  bool forReport = false;
}

/// The questions of the form: where the filter stands, by what, and which one.
class _Fields extends ConsumerWidget {
  const _Fields({
    required this.workspaceId,
    required this.chosen,
    required this.offersReport,
    required this.refresh,
  });

  final String workspaceId;
  final _Chosen chosen;
  final bool offersReport;

  /// Draws the form again after an answer.
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final people = ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewPersonalData);
    final numbered = chosen.of == SessionKpiDimension.weekday || chosen.of == SessionKpiDimension.hour;
    final key = (workspaceId: workspaceId, of: chosen.of);
    final names = biClassValueNames(ref, l10n, locale, workspaceId, chosen.of.name)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offersReport) ...[
          AppDropdownField<bool>(
            key: const ValueKey('bi-class-filter-where'),
            label: l10n.biFilterWhere,
            value: chosen.forReport,
            items: [(false, l10n.biEditorScopePage), (true, l10n.biEditorScopeReport)],
            onChanged: (v) {
              chosen.forReport = v ?? false;
              refresh();
            },
          ),
          const FormGap(),
        ],
        AppDropdownField<SessionKpiDimension>(
          key: const ValueKey('bi-class-filter-by'),
          label: l10n.biFilterBy,
          value: chosen.of,
          items: [
            for (final d in SessionKpiDimension.values)
              if (d.name != biTeacherDimension || people) (d, biDimensionName(l10n, d.name)),
          ],
          onChanged: (d) {
            chosen
              ..of = d ?? chosen.of
              ..value = null;
            refresh();
          },
        ),
        const FormGap(),
        switch (numbered ? null : ref.watch(biClassNamesProvider(key))) {
          AsyncError(:final error) => ReadFailureBanner(
            key: const ValueKey('bi-class-filter-unread'),
            error: error,
            onRetry: () => ref
              ..invalidate(biClassNamesReaderProvider(key))
              ..invalidate(biClassNamesProvider(key)),
          ),
          AsyncLoading() => const LinearProgressIndicator(),
          _ => AppDropdownField<String>(
            key: ValueKey('bi-class-filter-of-${chosen.of.name}'),
            label: biDimensionName(l10n, chosen.of.name),
            value: chosen.value,
            items: [for (final MapEntry(:key, :value) in names.entries) (key, value)],
            onChanged: (v) {
              chosen.value = v;
              refresh();
            },
          ),
        },
      ],
    );
  }
}
