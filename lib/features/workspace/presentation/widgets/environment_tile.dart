// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #917 — "is this workspace real?", asked of the one person entitled to
// answer.
//
// Only the OWNER, or an active co-owner, may declare a space production; an
// admin cannot quietly take the development mark off the documents they
// issue. What the switch does is declare_environment.dart's, shared with
// "Go live" on the check page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/environment_change.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_providers.dart';
import 'declare_environment.dart';
import 'test_side_contents.dart';

/// Which side the open business is on, for its owner or co-owner: the switch between live and test, what a test side holds, whether it
/// shows invented names, and the other side of the pair.
class WorkspaceEnvironmentTile extends ConsumerWidget {
  const WorkspaceEnvironmentTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null || !ref.watch(mayDeclareEnvironmentProvider)) return const SizedBox.shrink();
    final changing = ref.watch(environmentChangeProvider(workspace.id));
    final pairsOn = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.environmentPairs);
    return Column(children: [
      MergeSemantics(child: ListTile(
      key: const ValueKey('workspace-environment'),
      leading: Icon(workspace.isDevelopment
          ? Icons.science_outlined
          : Icons.verified_outlined),
      title: Text(l10n.environmentLabel),
      subtitle: Text(
        workspace.isDevelopment
            ? l10n.environmentDev
            : l10n.environmentRealAlone,
      ),
      trailing: Switch(
        key: const ValueKey('workspace-environment-switch'),
        value: !workspace.isDevelopment,
        onChanged: changing
            ? null
            : (real) => declareEnvironment(
                  ref,
                  workspace,
                  real ? WorkspaceEnvironment.production : WorkspaceEnvironment.development,
                ),
      ),
      )),
      if (workspace.isDevelopment) TestSideContents(workspace: workspace),
      // #987 — the other side of the pair.
      if (pairsOn)
        ListTile(
          key: const ValueKey('workspace-create-twin'),
          leading: const Icon(Icons.copy_all_outlined),
          title: Text(workspace.pairId.isEmpty
              ? (l10n.environmentPairsCreateTwin)
              : workspace.isDevelopment
                  ? (l10n.environmentPairsPairedProd)
                  : (l10n.environmentPairsPairedDev)),
          subtitle: workspace.pairId.isEmpty
              ? Text(l10n.environmentPairsCreateTwinDesc)
              : null,
          enabled: workspace.pairId.isEmpty,
          onTap: workspace.pairId.isEmpty
              ? () => _createTwin(context, ref, workspace)
              : null,
        ),
    ]);
  }

  Future<void> _createTwin(
      BuildContext context, WidgetRef ref, Workspace workspace) async {
    final l10n = context.l10n;
    if (!await runGuarded(
      context,
      domain: 'workspace',
      message: 'twin creation failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref
          .read(workspaceRepositoryProvider)
          .createWorkspaceTwin(workspace.id),
    )) {
      return;
    }
    ref
      ..invalidate(myWorkspacesProvider)
      ..invalidate(currentWorkspaceProvider);
    if (!context.mounted) return;
    AppSnack.success(
        context, l10n.environmentPairsTwinCreated);
  }
}
