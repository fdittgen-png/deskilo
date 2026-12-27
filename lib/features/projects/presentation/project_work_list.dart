// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recorded work of a project as a list to narrow, add up, export and invoice. The totals are those of the rows shown:
// the server answers the whole work of a project at once, so none of them covers only a part. Nothing recorded and nothing
// found are said apart; that the work could not be read is said by the page around it.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/board/board_filters.dart';
import '../../../core/ui/inline_banner.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_milestone.dart';
import '../domain/project_work_filter.dart';
import '../domain/project_work_report.dart';
import '../providers/project_milestone_providers.dart';
import 'project_entry_card.dart';
import 'project_parts.dart';
import 'project_time_words.dart';
import 'project_words.dart';
import 'project_work_export.dart';
import 'project_work_filters.dart';

/// The work of [shown] that [filter] keeps, in the workspace [workspaceId].
class ProjectWorkList extends ConsumerStatefulWidget {
  const ProjectWorkList({
    super.key,
    required this.workspaceId,
    required this.shown,
    required this.actions,
    required this.filter,
    required this.onFilter,
  });

  final String workspaceId;
  final ProjectShown shown;
  final ProjectPageActions actions;
  final ProjectWorkFilter filter;

  /// Keeps another filter; the page writes it into its address.
  final ValueChanged<ProjectWorkFilter> onFilter;

  @override
  ConsumerState<ProjectWorkList> createState() => _ProjectWorkListState();
}

class _ProjectWorkListState extends ConsumerState<ProjectWorkList> {
  /// The ids of the rows the person ticked for an invoice.
  final _ticked = <String>{};

  /// Who does work on the project or is on its team, by id; a name that is not known is empty.
  Map<String, String> _people() {
    final shown = widget.shown;
    return {
      for (final e in shown.entries)
        ?e.worker: shown.people.nameOf(e.worker) ?? '',
      for (final e in shown.entries)
        ?e.supplier: shown.supplierOf(e) ?? '',
    };
  }

  /// The tick of [entry]; one that is not ready has none to give and says why.
  ProjectEntryTick _tickOf(ProjectEntry entry) {
    final l10n = context.l10n;
    final reason = switch (entry.state) {
      _ when entry.invoiceable => null,
      final state? => projectEntryStateText(l10n, state),
      null => l10n.projectWorkNotOnInvoice,
    };
    return (
      ticked: _ticked.contains(entry.id),
      reason: reason,
      // recorder-key-exempt: the box of the entry carries the key
      onChanged: (on) => setState(() => on ? _ticked.add(entry.id) : _ticked.remove(entry.id)),
    );
  }

  /// The titles of the project's milestones by their ids, and whether they were read; null while the function is off.
  ({Map<String, String> titles, bool known})? _milestones() {
    if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.projectMilestones)) return null;
    final key = (workspaceId: widget.workspaceId, project: widget.shown.project.id);
    final read = ref.watch(projectMilestonesProvider(key)).settled;
    return (
      titles: {
        for (final m in read ?? const <ProjectMilestone>[]) m.id: m.title, // empty-ok: a filter without names yet
        // until the names are read nobody can say that one is gone
        if (read == null) ?widget.filter.milestone: context.l10n.projectMilestoneColumn,
      },
      known: read != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, shown = widget.shown;
    final milestones = _milestones();
    // the function switched off takes its filter away; the address keeps it for when it is on again
    final filter = milestones == null ? widget.filter.forMilestone(null) : widget.filter;
    final report = ProjectWorkReport.of(
      shown.entries,
      filter,
      today: shown.today,
      digits: Currencies.minorDigits(appFormatOf(context).currencyCode),
      seesCost: ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases),
    );
    final empty = Text(l10n.projectsTimelineEmpty, key: const ValueKey('project-work-empty'));
    if (!report.recorded && filter.count == 0) return empty;
    final people = _people();
    final named = {
      for (final MapEntry(:key, :value) in people.entries)
        if (value.isNotEmpty || key == filter.person) key: value.isEmpty ? l10n.refFacetPerson : value,
    };
    List<BoardFilterChoice<ProjectWorkFilter>> choicesOf(ProjectWorkFilter filter) =>
        projectWorkChoices(l10n, filter, people: named, milestones: milestones?.titles);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.sm),
        ProjectWorkFilters(
          key: const ValueKey('project-work-filters'),
          filter: filter,
          choicesOf: choicesOf,
          onChanged: widget.onFilter,
        ),
        ..._gone(filter, people, milestones?.titles),
        if (!report.recorded)
          empty
        else if (report.rows.isEmpty)
          Padding(
            padding: AppSpacing.mdAll,
            child: Text(l10n.projectWorkNoneFound, key: const ValueKey('project-work-none')),
          )
        else
          ..._rows(report, choicesOf(filter), milestones?.titles),
      ],
    );
  }

  /// That what [filter] names is gone: a person who is not among the [people], one of the [milestones] that is not there.
  List<Widget> _gone(ProjectWorkFilter filter, Map<String, String> people, Map<String, String>? milestones) => [
    if (filter.milestone case final milestone? when milestones != null && !milestones.containsKey(milestone))
      _said(context.l10n.projectWorkMilestoneGone, 'project-work-milestone-gone'),
    if (filter.person case final person? when !people.containsKey(person))
      _said(context.l10n.projectWorkPersonGone, 'project-work-person-gone'),
  ];

  /// The rows of [report] with their totals and what can be done with them together.
  List<Widget> _rows(
    ProjectWorkReport report,
    List<BoardFilterChoice<ProjectWorkFilter>> choices,
    Map<String, String>? milestones,
  ) {
    final l10n = context.l10n, shown = widget.shown;
    final invoice = widget.actions.invoiceSelected;
    // a row that went out of sight or is no longer ready goes on no invoice
    final ticked = {
      for (final e in report.rows)
        if (_ticked.contains(e.id) && e.invoiceable) e.id,
    };
    return [
      _TotalsLine(totals: report.totals, seesCost: report.seesCost),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          if (invoice != null)
            FilledButton.tonal(
              key: const ValueKey('project-work-invoice'),
              onPressed: ticked.isEmpty ? null : () => invoice(ticked),
              child: Text(l10n.projectWorkInvoiceSelected(ticked.length)),
            ),
          if (ref.watch(myPermissionsProvider).contains(WorkspacePermission.exportData))
            TextButton.icon(
              key: const ValueKey('project-work-export'),
              icon: const Icon(Icons.download_outlined),
              label: Text(l10n.projectWorkExport),
              onPressed: () => unawaited(
                ProjectWorkExport(context, ref).save(
                  report: report,
                  shown: shown,
                  choices: choices,
                  milestones: milestones,
                ),
              ),
            ),
        ],
      ),
      for (final e in report.rows)
        ProjectEntryCard(
          entry: e,
          supplier: shown.supplierOf(e),
          people: shown.people,
          actions: widget.actions.entry,
          tick: invoice == null ? null : _tickOf(e),
        ),
    ];
  }

  /// A sentence about the filter, above the list.
  Widget _said(String text, String key) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: InlineBanner(
      key: ValueKey(key),
      icon: Icons.filter_alt_off_outlined,
      severity: InlineBannerSeverity.info,
      text: text,
    ),
  );
}

/// What the rows shown come to, and by which day they are counted.
class _TotalsLine extends StatelessWidget {
  const _TotalsLine({required this.totals, required this.seesCost});

  final ProjectWorkTotals totals;

  /// The person reads the work of suppliers too; otherwise the line says that it is not in the list.
  final bool seesCost;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = appFormatOf(context), text = Theme.of(context).textTheme;
    final t = totals;
    return Padding(
      key: const ValueKey('project-work-totals'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (name, figure) in [
                (l10n.dataReportColumnHours, projectTimeText(l10n, format, t.minutes)),
                (l10n.projectWorkBillableHours, projectTimeText(l10n, format, t.billableMinutes)),
                (l10n.projectWorkNet, format.money(t.net)),
                if (t.cost case final cost?) (l10n.projectWorkCost, format.money(cost)),
              ])
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(name, style: text.bodySmall), Text(figure, style: text.titleMedium)],
                  ),
                ),
            ],
          ),
          Text(l10n.projectWorkByDay, style: text.bodySmall),
          if (t.later > 0)
            Text(l10n.projectWorkLater(projectTimeText(l10n, format, t.laterMinutes), format.money(t.laterNet))),
          if (t.costsWithVat > 0) Text(l10n.projectsCostsWithVat(t.costsWithVat)),
          if (!seesCost) Text(l10n.projectWorkNoSuppliers, style: text.bodySmall),
        ],
      ),
    );
  }
}
