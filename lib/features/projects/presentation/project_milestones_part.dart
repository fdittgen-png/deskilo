// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The part "Milestones" of a project's page: what it delivers and by when, a table where there is room and cards on a
// phone, and what a person does with each milestone. Changes are the server's: the part reads again after each.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/kit/row_menu.dart';
import '../../../core/ui/open_modal.dart';
import '../data/project_milestone_repository.dart';
import '../domain/project.dart';
import '../domain/project_milestone.dart';
import '../providers/project_milestone_providers.dart';
import 'project_milestone_form.dart';
import 'project_milestone_words.dart';
import 'project_parts.dart';
import 'project_words.dart';

/// The narrowest part a table fits in; below it each milestone is a card.
const _tableFrom = 640.0;

/// The milestones of the project [shown] in the workspace [workspaceId].
class ProjectMilestonesPart extends ConsumerStatefulWidget {
  const ProjectMilestonesPart({
    super.key,
    required this.workspaceId,
    required this.shown,
    required this.onReview,
    required this.onOpenLine,
  });

  final String workspaceId;
  final ProjectShown shown;

  /// Opens the choice of the work for an invoice with the lines of a milestone ticked.
  final ValueChanged<ProjectMilestone> onReview;

  /// Opens the draft or the invoice the line of a milestone stands on.
  final ValueChanged<ProjectEntry> onOpenLine;

  @override
  ConsumerState<ProjectMilestonesPart> createState() => _ProjectMilestonesPartState();
}

class _ProjectMilestonesPartState extends ConsumerState<ProjectMilestonesPart> {
  bool _busy = false, _archived = false;

  Project get _project => widget.shown.project;

  ({String workspaceId, String project}) get _key => (workspaceId: widget.workspaceId, project: _project.id);

  /// Opens the form of [milestone], or of a new one beside [all], and says how many hours its price holds.
  Future<void> _edit(List<ProjectMilestone> all, [ProjectMilestone? milestone]) async {
    final held = await openProjectMilestone(
      context,
      workspaceId: widget.workspaceId,
      project: _project,
      others: all,
      milestone: milestone,
    );
    if (held != null && held > 0 && mounted) AppSnack.info(context, context.l10n.projectMilestoneHeld(held));
  }

  /// Asks for the day of [act] and does it.
  Future<void> _reach(ProjectMilestoneAct act, ProjectMilestone milestone) => openProjectMilestoneReached(
    context,
    act,
    workspaceId: widget.workspaceId,
    project: _project,
    milestone: milestone,
    today: widget.shown.today,
  );

  /// Does [act] with [milestone] at once. Whatever comes of it is read again: after a refusal too, as somebody else may
  /// have been faster.
  Future<void> _do(ProjectMilestoneAct act, ProjectMilestone milestone) async {
    if (_busy) return;
    if (act == ProjectMilestoneAct.remove && !await _confirmRemoval(milestone) || !mounted) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    final problem = await guardSave(
      domain: 'projects',
      message: 'milestone ${act.name} failed',
      action: () => ref.read(projectMilestoneRepositoryProvider).change(widget.workspaceId, act, milestone),
      problem: (e) => projectMilestoneFailureText(l10n, e),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) AppSnack.error(context, problem);
    await savedTo(ref, projectMilestoneTables);
  }

  /// Whether the person wants [milestone] gone for good.
  Future<bool> _confirmRemoval(ProjectMilestone milestone) async =>
      await showAppDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.l10n.projectMilestoneRemoveTitle(milestone.title)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(MaterialLocalizations.of(c).cancelButtonLabel),
            ),
            TextButton(
              key: const ValueKey('milestone-remove-confirm'),
              onPressed: () => Navigator.pop(c, true),
              child: Text(c.l10n.projectMilestoneRemove),
            ),
          ],
        ),
      ) ??
      false;

  /// What the menu of [m] among [all] offers; a closed project is only tidied up.
  List<RowAction> _menu(List<ProjectMilestone> all, ProjectMilestone m) {
    final l10n = context.l10n, open = !_project.closed;
    RowAction act(ProjectMilestoneAct act, String label, IconData icon, {bool destructive = false}) => RowAction(
      id: act.name,
      label: label,
      icon: icon,
      destructive: destructive,
      onSelected: () => _do(act, m),
    );
    if (m.archived) return [act(ProjectMilestoneAct.restore, l10n.projectMilestoneRestore, Icons.unarchive_outlined)];
    return [
      if (open)
        RowAction(
          id: 'edit',
          label: l10n.projectMilestoneEdit,
          icon: Icons.edit_outlined,
          onSelected: () => _edit(all, m),
        ),
      if (open && m.achieved)
        RowAction(
          id: ProjectMilestoneAct.reopen.name,
          label: l10n.projectMilestoneReopen,
          icon: Icons.undo,
          disabledReason: m.priceStands ? l10n.projectMilestoneOnDocument : null,
          onSelected: () => _do(ProjectMilestoneAct.reopen, m),
        ),
      act(ProjectMilestoneAct.archive, l10n.projectMilestoneArchive, Icons.archive_outlined),
      if (open && !m.achieved && !widget.shown.entries.any((e) => e.milestone == m.id))
        act(ProjectMilestoneAct.remove, l10n.projectMilestoneRemove, Icons.delete_outline, destructive: true),
    ];
  }

  /// The one thing to do next with [m]; null when nothing is.
  Widget? _next(ProjectMilestone m) {
    final l10n = context.l10n;
    Widget button(String key, String label, VoidCallback onPressed) =>
        TextButton(key: ValueKey('milestone-$key-${m.id}'), onPressed: onPressed, child: Text(label));
    final line = widget.shown.entries.where((e) => e.id == m.line?.id).firstOrNull;
    if (m.priceStands && line != null) {
      return button('open', l10n.projectMilestoneOpenDocument, () => widget.onOpenLine(line));
    }
    if (_project.closed) return null;
    if (m.ready) return button('review', l10n.projectMilestoneReview, () => widget.onReview(m));
    return switch (m.state) {
      ProjectMilestoneState.planned =>
        button('achieve', l10n.projectMilestoneAchieve, () => _reach(ProjectMilestoneAct.achieve, m)),
      ProjectMilestoneState.awaiting =>
        button('accept', l10n.projectMilestoneAccept, () => _reach(ProjectMilestoneAct.accept, m)),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) => AsyncReadBody<List<ProjectMilestone>>.part(
    value: ref.watch(projectMilestonesProvider(_key)),
    onRetry: () => ref.invalidate(projectMilestonesProvider(_key)),
    retryKey: const ValueKey('milestones-retry'),
    data: _content,
  );

  /// The milestones [all], the archived ones when they are asked for, and the way to a new one.
  Widget _content(List<ProjectMilestone> all) {
    final l10n = context.l10n;
    final aside = all.where((m) => m.archived).length;
    final rows = [for (final m in all) if (_archived || !m.archived) m];
    return AbsorbPointer(
      absorbing: _busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rows.isEmpty)
            EmptyState(
              icon: Icons.flag_outlined,
              title: l10n.projectMilestonesEmpty,
              subtitle: l10n.projectMilestonesEmptyHelp,
            ),
          Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: rows.isEmpty ? WrapAlignment.center : WrapAlignment.start,
            children: [
              if (!_project.closed)
                FilledButton.tonalIcon(
                  key: const ValueKey('milestone-add'),
                  onPressed: () => unawaited(_edit(all)),
                  icon: const Icon(Icons.add),
                  label: Text(all.isEmpty ? l10n.projectMilestoneAddFirst : l10n.projectMilestoneAdd),
                ),
              if (aside > 0)
                FilterChip(
                  key: const ValueKey('milestones-archived'),
                  label: Text(l10n.projectMilestonesArchived(aside)),
                  selected: _archived,
                  onSelected: (on) => setState(() => _archived = on),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (rows.isNotEmpty)
            LayoutBuilder(
              builder: (context, box) => box.maxWidth >= MediaQuery.textScalerOf(context).scale(_tableFrom)
                  ? _table(all, rows)
                  : Column(children: [for (final m in rows) _card(all, m)]),
            ),
        ],
      ),
    );
  }

  /// The weight of [m] with its share of the whole; an archived one that was never achieved has none.
  String _weight(List<ProjectMilestone> all, ProjectMilestone m) => m.counts
      ? '${m.weight} · ${context.l10n.projectMilestonePercent(projectMilestoneShare(m.weight, all, except: m.id))}'
      : '${m.weight}';

  /// The price of [m] in the business's currency; empty for none.
  String _price(ProjectMilestone m) => m.amount == null ? '' : projectMoney(appFormatOf(context), m.amount!);

  /// The state of [m] in words, with its day below it.
  Widget _state(ProjectMilestone m) {
    final reached = projectMilestoneReachedText(context.l10n, appFormatOf(context), m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(projectMilestoneStateText(context.l10n, m.state)),
        if (reached != null) Text(reached, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  /// The ⋯ button of [m].
  Widget _more(List<ProjectMilestone> all, ProjectMilestone m, Widget child, {bool expand = false}) => RowMenu(
    actions: _menu(all, m),
    keyPrefix: 'milestone-${m.id}',
    buttonKey: ValueKey('milestone-menu-${m.id}'),
    fullTarget: true,
    expand: expand,
    child: child,
  );

  /// The [rows] as a table.
  Widget _table(List<ProjectMilestone> all, List<ProjectMilestone> rows) {
    final l10n = context.l10n, theme = Theme.of(context);
    Widget cell(Widget child) => Padding(padding: const EdgeInsets.all(AppSpacing.xs), child: child);
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: FlexColumnWidth(3),
        1: FlexColumnWidth(1.4),
        2: FlexColumnWidth(1.2),
        3: FlexColumnWidth(1.4),
        4: FlexColumnWidth(2),
        5: FlexColumnWidth(3.2),
      },
      border: TableBorder(horizontalInside: BorderSide(color: theme.colorScheme.outlineVariant)),
      children: [
        TableRow(
          children: [
            for (final heading in [
              l10n.projectMilestoneColumn,
              l10n.projectMilestoneFieldDue,
              l10n.projectMilestoneFieldWeight,
              l10n.projectMilestoneColumnPrice,
              l10n.projectMilestoneColumnState,
              l10n.projectMilestoneColumnInvoice,
            ])
              cell(Text(heading, style: theme.textTheme.labelMedium)),
          ],
        ),
        for (final m in rows)
          TableRow(
            key: ValueKey('milestone-${m.id}'),
            children: [
              cell(Text(m.title)),
              cell(Text(m.due == null ? '' : appFormatOf(context).isoDay(m.due!))),
              cell(Text(_weight(all, m))),
              cell(Text(_price(m))),
              cell(_state(m)),
              _more(
                all,
                m,
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.xs,
                  children: [
                    if (projectMilestoneLineText(l10n, m) case final line?) Text(line),
                    ?_next(m),
                  ],
                ),
                expand: true,
              ),
            ],
          ),
      ],
    );
  }

  /// [m] as a card.
  Widget _card(List<ProjectMilestone> all, ProjectMilestone m) {
    final l10n = context.l10n;
    final facts = [if (m.due != null) appFormatOf(context).isoDay(m.due!), _weight(all, m), if (m.amount != null) _price(m)];
    return KitCard(
      key: ValueKey('milestone-${m.id}'),
      child: _more(
        all,
        m,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(m.title, style: Theme.of(context).textTheme.titleMedium),
            Text(facts.join(' · ')),
            _state(m),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.xs,
              children: [
                if (projectMilestoneLineText(l10n, m) case final line?) Text(line),
                ?_next(m),
              ],
            ),
          ],
        ),
        expand: true,
      ),
    );
  }
}
