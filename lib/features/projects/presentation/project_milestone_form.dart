// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The forms of a milestone: its values, and the day it was achieved or accepted. What the server would refuse is said
// before it is sent; when somebody else was faster, what was typed stays until the person reads the new state.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_dates.dart' show projectDay;
import '../domain/project_milestone.dart';
import '../domain/project_rules.dart';
import '../providers/project_milestone_providers.dart';
import 'project_milestone_words.dart';

/// The fields, by the key each shows its problem under.
const _title = 'title', _due = 'due', _weight = 'weight', _amount = 'amount', _by = 'by', _reference = 'reference';

/// The tables a change of a milestone writes to: its own, and the work its line is among.
const projectMilestoneTables = ['project_milestones', 'project_entries'];

/// Opens the form of [milestone] of [project], or of a new one, beside the [others]. Answers how many open hours a price
/// set just now holds; null for none, and when nothing was saved.
Future<int?> openProjectMilestone(
  BuildContext context, {
  required String workspaceId,
  required Project project,
  required List<ProjectMilestone> others,
  ProjectMilestone? milestone,
}) async {
  final l10n = context.l10n, save = MaterialLocalizations.of(context).saveButtonLabel;
  final digits = Currencies.minorDigits(appFormatOf(context).currencyCode);
  final editor = _MilestoneEditor(project, others, milestone, digits);
  int? held;
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: milestone == null ? l10n.projectMilestoneAdd : l10n.projectMilestoneEdit,
      submitLabel: save,
      submitKey: const ValueKey('milestone-save'),
      onDispose: editor.fields.dispose,
      validate: () => editor.problems(l10n),
      onSubmit: () => guardSave(
        domain: 'projects',
        message: 'milestone save failed',
        action: () async {
          held = await ref.read(projectMilestoneActionsProvider).save(workspaceId, editor.draft);
          await savedTo(ref, projectMilestoneTables);
        },
        problem: (e) {
          editor.overtaken = projectMilestoneChanged(e);
          return projectMilestoneFailureText(l10n, e);
        },
      ),
      builder: (context, refresh) => [
        if (editor.unread case final problem?)
          Text(
            problem,
            key: const ValueKey('milestone-read-again-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (editor.overtaken)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('milestone-read-again'),
              onPressed: () => _readAgain(ref, l10n, workspaceId, editor, refresh),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.projectMilestoneReadAgain),
            ),
          ),
        ..._fields(context, editor, refresh),
      ],
    ),
  );
  return held;
}

/// Puts what the server holds now into the form of [editor], in place of what was typed. Where it cannot be read, what was
/// typed stays and the form says why.
Future<void> _readAgain(
  WidgetRef ref,
  AppLocalizations l10n,
  String workspaceId,
  _MilestoneEditor editor,
  VoidCallback refresh,
) async {
  editor.unread = await guardSave(
    domain: 'projects',
    message: 'milestone read failed',
    action: () async {
      final now = await ref.read(projectMilestoneActionsProvider).of(workspaceId, editor.project.id);
      editor.adopt(now);
    },
    problem: (e) => projectMilestoneFailureText(l10n, e),
  );
  // the form may have been closed while the server answered
  if (ref.context.mounted) refresh();
}

/// What is typed so far for a milestone.
class _MilestoneEditor {
  _MilestoneEditor(this.project, this.others, this.before, this.digits)
    : id = before?.id ?? newRequestId(),
      fields = FormControllers({_title: '', _weight: '', _amount: ''}) {
    _fill();
  }

  final Project project;
  final String id;

  /// The decimals of the business's currency.
  final int digits;
  final FormControllers fields;
  List<ProjectMilestone> others;

  /// The milestone as it was read; null for a new one.
  ProjectMilestone? before;
  DateTime? due;
  bool accepts = false;

  /// Whether somebody else changed it since.
  bool overtaken = false;

  /// Why the new state could not be read; null while nothing went wrong.
  String? unread;

  /// Its line is on a draft or an invoice.
  bool get priceStands => before?.priceStands ?? false;

  /// Shows the values of [before].
  void _fill() {
    fields[_title].text = before?.title ?? '';
    fields[_weight].text = before == null ? '' : '${before!.weight}';
    fields[_amount].text = switch (before?.amount) {
      final amount? => projectAmountText(amount),
      null => '',
    };
    due = DateTime.tryParse(before?.due ?? '');
    accepts = before?.needsAcceptance ?? false;
  }

  /// Takes over the milestones as they are [now].
  void adopt(List<ProjectMilestone> now) {
    others = now;
    before = now.where((m) => m.id == id).firstOrNull ?? before;
    overtaken = false;
    _fill();
  }

  /// The share the typed weight is today; null while it is no weight.
  int? get share => switch (projectMilestoneWeight(fields.text(_weight))) {
    final weight? => projectMilestoneShare(weight, others, except: id),
    null => null,
  };

  /// What is wrong with what was typed, by the field that shows it. A due day that stood before is not asked about again.
  Map<String, String> problems(AppLocalizations l10n) => {
    if (projectMilestoneTitleProblem(fields.text(_title)) != null) _title: l10n.projectsRequired,
    if (projectMilestoneWeight(fields.text(_weight)) == null) _weight: l10n.projectMilestoneWeightProblem,
    if (due case final day? when projectDay(day) != before?.due && !projectHoldsDay(project, projectDay(day)))
      _due: l10n.projectMilestoneDayOutside,
    if (!priceStands && projectFieldProblem(fields.text(_amount), optional: true, decimals: digits) != null)
      _amount: l10n.projectMilestoneAmountProblem(digits),
  };

  /// The milestone as typed.
  ProjectMilestoneDraft get draft => ProjectMilestoneDraft(
    id: id,
    project: project.id,
    title: fields.text(_title).trim(),
    weight: projectMilestoneWeight(fields.text(_weight))!,
    due: due == null ? null : projectDay(due!),
    amount: switch (projectNumberText(fields.text(_amount))) {
      '' => null,
      final amount => amount,
    },
    needsAcceptance: accepts,
    revision: before?.revision,
  );
}

/// The fields over [editor]; [refresh] draws them again when the share changes.
List<Widget> _fields(BuildContext context, _MilestoneEditor editor, VoidCallback refresh) {
  final l10n = context.l10n;
  return [
    AppTextField(
      key: const ValueKey('milestone-title'),
      controller: editor.fields[_title],
      fieldKey: _title,
      label: l10n.projectMilestoneFieldTitle,
      maxLength: ProjectMilestone.longestText,
      textCapitalization: TextCapitalization.sentences,
    ),
    const FormGap(),
    AppDateField(
      key: ValueKey('milestone-due-${editor.before?.revision}'),
      fieldKey: _due,
      label: l10n.projectMilestoneFieldDue,
      value: editor.due,
      onChanged: (read) => editor.due = read.date,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('milestone-weight'),
      controller: editor.fields[_weight],
      fieldKey: _weight,
      label: l10n.repartitionWizardWeight,
      helper: switch (editor.share) {
        final share? => l10n.projectMilestoneShare(appFormatOf(context).ratePercent(share)),
        null => l10n.projectMilestoneWeightHelp,
      },
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (_) => refresh(),
    ),
    const FormGap(),
    if (editor.priceStands)
      Text(
        editor.before!.line!.state == ProjectEntryState.invoiced
            ? l10n.projectMilestonePriceInvoiced
            : l10n.projectMilestonePriceOnDraft,
      )
    else ...[
      AppTextField(
        key: const ValueKey('milestone-amount'),
        controller: editor.fields[_amount],
        fieldKey: _amount,
        label: l10n.projectMilestoneFieldPrice,
        helper: l10n.projectMilestonePriceHelp,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
      ),
      AppSwitchRow(
        key: const ValueKey('milestone-accepts'),
        title: l10n.projectMilestoneAccepts,
        subtitle: l10n.projectMilestoneAcceptsHelp,
        value: editor.accepts,
        onChanged: (on) {
          editor.accepts = on;
          refresh();
        },
      ),
    ],
  ];
}

/// Asks for the day [milestone] of [project] was achieved, or with [ProjectMilestoneAct.accept] accepted, and by whom;
/// [today] stands there already. True once it was saved.
Future<bool> openProjectMilestoneReached(
  BuildContext context,
  ProjectMilestoneAct act, {
  required String workspaceId,
  required Project project,
  required ProjectMilestone milestone,
  required String today,
}) async {
  final l10n = context.l10n, save = MaterialLocalizations.of(context).saveButtonLabel;
  final accepts = act == ProjectMilestoneAct.accept;
  final fields = FormControllers({_by: '', _reference: ''});
  DateTime? day = DateTime.parse(today);
  var saved = false;
  String? problem() => switch (day) {
    null => l10n.projectsRequired,
    final day when projectDay(day).compareTo(today) > 0 => l10n.projectMilestoneDayToCome,
    final day when projectDay(day).compareTo(milestone.achievedOn ?? '') < 0 => l10n.projectMilestoneDayBefore,
    final day when milestone.amount != null && !projectHoldsDay(project, projectDay(day)) =>
      l10n.projectMilestoneDayOutside,
    _ => null,
  };
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: accepts ? l10n.projectMilestoneAccept : l10n.projectMilestoneAchieve,
      submitLabel: save,
      submitKey: const ValueKey('milestone-reach-save'),
      onDispose: fields.dispose,
      validate: () => {_due: ?problem()},
      onSubmit: () => guardSave(
        domain: 'projects',
        message: 'milestone ${act.name} failed',
        action: () async {
          await ref
              .read(projectMilestoneActionsProvider)
              .change(
                workspaceId,
                act,
                milestone,
                day: projectDay(day!),
                acceptedBy: _typed(fields, _by),
                reference: _typed(fields, _reference),
              );
          saved = true;
          await savedTo(ref, projectMilestoneTables);
        },
        problem: (e) => projectMilestoneFailureText(l10n, e),
      ),
      builder: (context, _) => [
        Text(milestone.title),
        const FormGap(),
        AppDateField(
          key: const ValueKey('milestone-reached-on'),
          fieldKey: _due,
          label: accepts ? l10n.projectMilestoneAcceptedOn : l10n.projectMilestoneAchievedOn,
          value: day,
          onChanged: (read) => day = read.date,
        ),
        if (accepts) ...[
          const FormGap(),
          AppTextField(
            key: const ValueKey('milestone-accepted-by'),
            controller: fields[_by],
            label: l10n.projectMilestoneAcceptedBy,
            maxLength: ProjectMilestone.longestText,
            textCapitalization: TextCapitalization.words,
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('milestone-reference'),
            controller: fields[_reference],
            label: l10n.projectMilestoneReference,
            maxLength: ProjectMilestone.longestText,
          ),
        ],
      ],
    ),
  );
  return saved;
}

/// What was typed under [key] of [fields]; null for nothing.
String? _typed(FormControllers fields, String key) => switch (fields.text(key).trim()) {
  '' => null,
  final text => text,
};

/// Whether the person wants [milestone] gone for good.
Future<bool> confirmProjectMilestoneRemoval(BuildContext context, ProjectMilestone milestone) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.l10n.projectMilestoneRemoveTitle(milestone.title)),
        actions: [
          TextButton(
            key: const ValueKey('milestone-remove-cancel'),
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
