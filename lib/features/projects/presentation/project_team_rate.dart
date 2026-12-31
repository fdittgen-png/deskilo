// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an hour of a member on the team is invoiced at: said on their line of the project's page and set there. Until there is
// a rate the member's time counts and is not billable. Whoever invoices the work puts themselves on a team with the same form.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_filing.dart';
import '../domain/member_time.dart' show MemberProject;
import '../domain/project.dart';
import '../domain/project_draft.dart';
import '../providers/project_providers.dart';
import 'project_price_form.dart';
import 'project_words.dart';

/// What the keys of the form of a rate begin with.
const _form = 'project-team-rate';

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
Future<void> openProjectTeamRate(BuildContext context, String workspaceId, ProjectEntry entry, String name) => askProjectPrice(
  context,
  (
    name: _form,
    title: context.l10n.projectTeamRateOf(name),
    above: null,
    submit: null,
    help: context.l10n.projectTeamRateHelp,
    needed: false,
    vat: null,
  ),
  stands: entry.sell,
  save: (actions, sell) => actions.rate(workspaceId, entry, sell),
);

/// Asks the reader for the rate of their own place [entry] on the team of the project called [project], and wants one; true
/// once it is saved.
Future<bool> openOwnRate(BuildContext context, String workspaceId, ProjectEntry entry, {required String project}) =>
    askProjectPrice(
      context,
      (
        name: _form,
        title: context.l10n.projectTeamRateSet,
        above: project,
        submit: null,
        help: context.l10n.projectTeamRateHelp,
        needed: true,
        vat: null,
      ),
      stands: entry.sell,
      save: (actions, sell) => actions.rate(workspaceId, entry, sell),
    );

/// Asks the member [me] for their rate and puts them on the team of [project] with it; true once they are on it.
Future<bool> openAddMe(BuildContext context, String workspaceId, MemberProject project, {required String me}) {
  final l10n = context.l10n, filing = ProjectFiling(newRequestId());
  return askProjectPrice(
    context,
    (
      name: _form,
      title: l10n.memberTimeAddMe,
      above: project.title,
      submit: l10n.memberTimeAddMe,
      help: l10n.projectTeamRateHelp,
      needed: true,
      vat: null,
    ),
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
