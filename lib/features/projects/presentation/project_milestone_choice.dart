// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which milestone a piece of work is for: asked in the form of a new entry, and of an entry that stands. Under a milestone
// with a price an hour is part of that price, unless the person says that it is invoiced beside it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_milestone.dart';
import '../domain/project_milestone_pick.dart';
import '../providers/project_milestone_providers.dart';
import 'project_contacts.dart' show ProjectMilestoneAsk;
import 'project_editor_state.dart';
import 'project_milestone_form.dart';
import 'project_milestone_words.dart';

/// The milestone the new entry of [editor] is for; there while its project has some that take work.
class ProjectMilestoneField extends ConsumerWidget {
  const ProjectMilestoneField({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after a choice is kept, to draw the form again.
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = editor.project;
    if (project == null) return const SizedBox.shrink();
    final key = (workspaceId: editor.request.workspaceId, project: project);
    final all = ref.watch(projectMilestonesProvider(key)).settled ?? const []; // empty-ok: an entry is filed without one too
    if (all.every((m) => m.archived)) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _milestoneFields(
        context,
        all,
        editor.milestone,
        // an hour nobody is billed for is not invoiced beside a price either
        isHour: editor.kind == ProjectKind.time && editor.priced,
        onChosen: onChosen,
      ),
    );
  }
}

/// The choice of one of [all] that take work, kept in [pick], and below a priced one, for an hour, whether it is invoiced
/// beside the price.
List<Widget> _milestoneFields(
  BuildContext context,
  List<ProjectMilestone> all,
  ProjectMilestonePick pick, {
  required bool isHour,
  required VoidCallback onChosen,
}) {
  final l10n = context.l10n;
  final chosen = all.where((m) => m.id == pick.id).firstOrNull;
  return [
    AppDropdownField<String>(
      key: const ValueKey('project-field-milestone'),
      label: l10n.projectMilestoneColumn,
      value: chosen?.id ?? '',
      items: [
        ('', l10n.projectMilestoneNone),
        for (final m in all)
          if (!m.archived || m.id == chosen?.id) (m.id, m.title),
      ],
      onChanged: (id) {
        pick.choose(id == null || id.isEmpty ? null : id);
        onChosen();
      },
    ),
    if (isHour && chosen?.amount != null) ...[
      const FormGap(),
      AppSwitchRow(
        key: const ValueKey('project-field-milestone-extra'),
        title: l10n.projectMilestoneExtra,
        subtitle: l10n.projectMilestoneExtraHelp,
        value: pick.extra,
        onChanged: (extra) {
          pick.sayExtra(extra: extra);
          onChosen();
        },
      ),
    ],
  ];
}

/// The milestone [entry] is for, by name, and the way to another one while the entry is on no document. The line the
/// price of a milestone put there keeps its milestone.
class ProjectEntryMilestone extends ConsumerWidget {
  const ProjectEntryMilestone({super.key, required this.entry, required this.onChoose});

  final ProjectEntry entry;

  /// Asks for another milestone; null on a closed project, and without the function.
  final ProjectMilestoneAsk? onChoose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
    if (workspace == null) return const SizedBox.shrink();
    final read = ref.watch(projectMilestonesProvider((workspaceId: workspace, project: entry.project)));
    final all = read.settled ?? const []; // empty-ok: the work is told without the name of its milestone
    final own = all.where((m) => m.id == entry.milestone).firstOrNull;
    final open = const {ProjectEntryState.ready, ProjectEntryState.notBillable}.contains(entry.state);
    final choose = open && all.any((m) => !m.archived) && all.every((m) => m.line?.id != entry.id) ? onChoose : null;
    if (own == null && choose == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (own != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Text(context.l10n.projectMilestoneOf(own.title)),
              ),
            if (choose != null)
              TextButton(
                key: ValueKey('project-entry-milestone-${entry.id}'),
                onPressed: () => choose(entry, all),
                child: Text(context.l10n.projectMilestoneChoose),
              ),
          ],
        ),
      ),
    );
  }
}

/// Asks which of the milestones [known] the [entry], which stands already, is for, and files the answer.
Future<void> openProjectEntryMilestone(
  BuildContext context,
  String workspaceId,
  ProjectEntry entry,
  List<ProjectMilestone> known,
) {
  final l10n = context.l10n, save = MaterialLocalizations.of(context).saveButtonLabel;
  final pick = ProjectMilestonePick(entry.milestone, extra: entry.state != ProjectEntryState.notBillable);
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.projectMilestoneChoose,
      submitLabel: save,
      submitKey: const ValueKey('entry-milestone-save'),
      onSubmit: () => guardSave(
        domain: 'projects',
        message: 'the milestone of an entry was not filed',
        action: () async {
          await ref
              .read(projectMilestoneActionsProvider)
              .put(workspaceId, entry, pick);
          await savedTo(ref, projectMilestoneTables);
        },
        problem: (e) => projectMilestoneFailureText(l10n, e),
      ),
      builder: (context, refresh) => _milestoneFields(
        context,
        known,
        pick,
        // without a price it cannot be invoiced beside one: it gets its own first
        isHour: entry.kind == ProjectKind.time && !entry.unpriced,
        onChosen: refresh,
      ),
    ),
  );
}
