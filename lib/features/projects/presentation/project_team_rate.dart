// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an hour of a member on the team is invoiced at: said on their line of the project's page and set there. Until there is
// a rate the member's time counts and is not billable. Whoever invoices the work puts themselves on a team with the same form.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactDecimal;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_actions.dart';
import '../application/project_filing.dart';
import '../application/project_refusal.dart';
import '../domain/member_time.dart' show MemberProject;
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_draft.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart';
import 'project_words.dart';

/// The form's only field.
const _sell = 'sell';

/// The rate of [entry], a member on the team who is called [name], for a person who may invoice; a project that is closed
/// shows it and lets nobody change it.
class ProjectTeamRate extends ConsumerWidget {
  const ProjectTeamRate({super.key, required this.entry, required this.name});

  final ProjectEntry entry;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(currentWorkspaceProvider).settled?.id;
    if (w == null || !ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n, rate = entry.sell;
    final recorded = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.projectTime);
    final closed = ref.watch(projectListProvider(w)).settled?.project(entry.project)?.closed ?? true;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(switch (rate) {
            final rate? => l10n.projectTeamRate(projectMoney(appFormatOf(context), rate)),
            null when recorded => l10n.projectTeamNoRateYet,
            null => l10n.projectTeamNoRate,
          }, key: ValueKey('project-team-rate-${entry.id}')),
          if (!closed)
            TextButton(
              key: ValueKey('project-team-rate-set-${entry.id}'),
              onPressed: () => unawaited(openProjectTeamRate(context, w, entry, name)),
              child: Text(l10n.projectTeamRateSet),
            ),
        ],
      ),
    );
  }
}

/// Opens the form of the rate of [entry], the member called [name]; left empty it takes the rate away.
@visibleForTesting
Future<void> openProjectTeamRate(BuildContext context, String workspaceId, ProjectEntry entry, String name) => _askRate(
  context,
  (title: context.l10n.projectTeamRateOf(name), project: null, submit: null),
  stands: entry.sell,
  save: (actions, sell) => actions.rate(workspaceId, entry, sell),
);

/// Asks the reader for the rate of their own place [entry] on the team of the project called [project], and wants one; true
/// once it is saved.
Future<bool> openOwnRate(BuildContext context, String workspaceId, ProjectEntry entry, {required String project}) =>
    _askRate(
      context,
      (title: context.l10n.projectTeamRateSet, project: project, submit: null),
      stands: entry.sell,
      needed: true,
      save: (actions, sell) => actions.rate(workspaceId, entry, sell),
    );

/// Asks the member [me] for their rate and puts them on the team of [project] with it; true once they are on it.
Future<bool> openAddMe(BuildContext context, String workspaceId, MemberProject project, {required String me}) {
  final l10n = context.l10n, filing = ProjectFiling(newRequestId());
  return _askRate(
    context,
    (title: l10n.memberTimeAddMe, project: project.title, submit: l10n.memberTimeAddMe),
    needed: true,
    requestId: filing.id,
    save: (actions, sell) => actions.add(
      workspaceId,
      // a member joins the whole project, from its first day; a place on the team takes no time of its own
      ProjectEntryDraft(
        id: filing.id,
        kind: ProjectKind.partner,
        project: project.id,
        label: l10n.invoiceMemberLabel,
        day: DateTime.parse(project.starts),
        minutes: 1,
        sell: sell,
        doer: (member: me),
      ),
      filing,
    ),
  );
}

/// What the form of a rate says: its title, the project above the field where the page around it does not name it, and the
/// button where it does more than save.
typedef _RateWords = ({String title, String? project, String? submit});

/// The form of a rate with its [words], opened on the one that [stands]. Unless a rate is [needed], the field may be left
/// empty. [save] files it; true once it did.
Future<bool> _askRate(
  BuildContext context,
  _RateWords words, {
  required Future<void> Function(ProjectActions actions, String? sell) save,
  ExactDecimal? stands,
  bool needed = false,
  String? requestId,
}) {
  final l10n = context.l10n, saveLabel = MaterialLocalizations.of(context).saveButtonLabel;
  final currency = appFormatOf(context).currencyCode, digits = Currencies.minorDigits(currency);
  final fields = FormControllers({_sell: stands == null ? '' : projectAmountText(stands)});
  var refused = const <String, String>{};
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: words.title,
      submitLabel: words.submit ?? saveLabel,
      submitKey: const ValueKey('project-team-rate-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (projectFieldProblem(fields.text(_sell), optional: !needed, decimals: digits) case final problem?)
          _sell: projectProblemText(l10n, problem, decimals: digits),
      },
      refusedFields: () => refused,
      onSubmit: () {
        refused = const {};
        final typed = projectNumberText(fields.text(_sell));
        return guardSave(
          domain: 'projects',
          message: 'project rate failed',
          requestId: requestId,
          saves: SavedTables(ref, const ['project_entries']),
          problem: (e) {
            if (projectRefusalOf(e) case (field: RefusedField.sell, :final reason, :final digits, entries: _)) {
              refused = {
                _sell: switch (ProjectAmountRefusal.of(reason)) {
                  ProjectAmountRefusal.tooLarge => l10n.projectsTooLarge,
                  _ => projectProblemText(l10n, ProjectFieldProblem.amount, decimals: digits ?? 0),
                },
              };
            }
            // the page behind the form still offers a project that somebody closed meanwhile
            if (projectClosed(e)) unawaited(savedTo(ref, const ['freelance_projects']));
            return projectFailureText(l10n, e);
          },
          action: () => save(ref.read(projectActionsProvider), typed.isEmpty ? null : typed),
        );
      },
      builder: (context, refresh) => [
        if (words.project case final project?) ...[Text(project, style: Theme.of(context).textTheme.titleSmall), const FormGap()],
        AppAmountField(
          key: const ValueKey('project-team-rate-field'),
          currency: currency,
          allowNegative: false,
          controller: fields[_sell],
          fieldKey: _sell,
          label: l10n.projectsFieldSellHourly,
          helper: l10n.projectTeamRateHelp,
        ),
      ],
    ),
  );
}
