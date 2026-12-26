// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an hour of a member on the team is invoiced at: said on their line of the project's page and set there. Until there is
// a rate the member records no time.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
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
    final closed = ref.watch(projectBookProvider(w)).settled?.project(entry.project)?.closed ?? true;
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
Future<void> openProjectTeamRate(BuildContext context, String workspaceId, ProjectEntry entry, String name) async {
  final l10n = context.l10n, save = MaterialLocalizations.of(context).saveButtonLabel;
  final currency = appFormatOf(context).currencyCode, digits = Currencies.minorDigits(currency);
  final fields = FormControllers({_sell: entry.sell == null ? '' : projectAmountText(entry.sell!)});
  var refused = const <String, String>{};
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.projectTeamRateOf(name),
      submitLabel: save,
      submitKey: const ValueKey('project-team-rate-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (projectFieldProblem(fields.text(_sell), optional: true, decimals: digits) case final problem?)
          _sell: projectProblemText(l10n, problem, decimals: digits),
      },
      refusedFields: () => refused,
      onSubmit: () {
        refused = const {};
        final typed = projectNumberText(fields.text(_sell));
        return guardSave(
          domain: 'projects',
          message: 'project rate failed',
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
            return projectFailureText(l10n, e);
          },
          action: () => ref.read(projectActionsProvider).rate(workspaceId, entry, typed.isEmpty ? null : typed),
        );
      },
      builder: (context, refresh) => [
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
