// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Going live on the check page. A business of its own is declared real by its owner, by the act of the switch in the
// settings, once its sample data is gone. In a pair the person goes over to the real side, which takes the configuration
// over there: a deployment only ever writes the side one stands on. Whoever cannot do it reads why and finds no button.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/environment_change.dart';
import '../../domain/go_live_way.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/go_live_providers.dart';
import '../../providers/workspace_providers.dart';
import 'declare_environment.dart';
import 'feature_needed_here.dart';
import 'sample_data_card.dart';

/// Takes the test business [workspace] live, with all its goal asks for or with [onlyWith], a milestone below it.
class GoLiveAct extends ConsumerWidget {
  const GoLiveAct({required this.workspace, this.onlyWith, super.key});

  final Workspace workspace;

  /// The milestone reached so far, in words; null once the goal itself is reached.
  final String? onlyWith;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final way = ref.watch(goLiveWayProvider);
    final changing = ref.watch(environmentChangeProvider(workspace.id));
    return switch (way) {
      NotLiveByThisPerson(:final why) => NoWayLiveLine(why),
      SampleDataFirst() => _ClearSampleData(workspaceId: workspace.id),
      // While it is not known which way it is, nobody is asked.
      null => _button(context, null),
      DeclaredReal() => _button(
        context,
        changing
            ? null
            : () => declareEnvironment(
                ref,
                workspace,
                WorkspaceEnvironment.production,
              ),
      ),
      TakenOverByRealSide() => _button(
        context,
        changing
            ? null
            : () => ref
                  .read(environmentChangeProvider(workspace.id).notifier)
                  .once(() => _goOver(context, ref, way)),
      ),
    };
  }

  Widget _button(BuildContext context, VoidCallback? onPressed) {
    final l10n = context.l10n;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: switch (onlyWith) {
        null => FilledButton.icon(
          key: const ValueKey('setup-launch-go-live'),
          icon: const Icon(Icons.rocket_launch),
          label: Text(l10n.setupLaunchGoLive),
          onPressed: onPressed,
        ),
        final milestone => OutlinedButton.icon(
          key: const ValueKey('setup-launch-open-lower'),
          icon: const Icon(Icons.rocket_launch_outlined),
          label: Text(l10n.setupLaunchOpenLower(milestone)),
          onPressed: onPressed,
        ),
      },
    );
  }

  /// Enters the real side and opens the page where the configuration is taken over. The address changes with the business,
  /// so that no page of the test side is left under it.
  Future<void> _goOver(
    BuildContext context,
    WidgetRef ref,
    TakenOverByRealSide way,
  ) async {
    if (!await _confirmTakeOver(context) || !context.mounted) return;
    final router = GoRouter.of(context);
    final businesses = ref.read(activeWorkspaceIdProvider.notifier);
    final entered = businesses.select(way.real.id);
    router.go(way.toDeployment ? Routes.deployment : Routes.setupLaunch);
    await entered;
  }
}

/// Why the person cannot take the open test business live.
class NoWayLiveLine extends StatelessWidget {
  const NoWayLiveLine(this.why, {super.key});

  final NoWayLive why;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return InlineBanner(
      key: ValueKey('setup-launch-no-way-${why.name}'),
      icon: Icons.info_outline,
      severity: InlineBannerSeverity.info,
      text: switch (why) {
        NoWayLive.staysTest => l10n.refusalClockStaysTest,
        NoWayLive.notItsOwner => l10n.setupLaunchOwnerOnly,
        NoWayLive.realSideNotOpen => l10n.setupLaunchRealSideNotOpen,
        NoWayLive.mayNotDeploy => l10n.deploymentNeedsProdPermission,
      },
    );
  }
}

/// The sample data still in the business, in the place of the button: a real business has none.
class _ClearSampleData extends StatelessWidget {
  const _ClearSampleData({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InlineBanner(
        key: const ValueKey('setup-launch-sample-data'),
        icon: Icons.info_outline,
        severity: InlineBannerSeverity.info,
        text: context.l10n.refusalSampleData,
      ),
      const SizedBox(height: AppSpacing.sm),
      SampleDataCard(workspaceId: workspaceId),
    ],
  );
}

/// On the real side of a pair, the way to take over what the test side holds; nothing in a business without one.
class TakeOverFromTestSide extends ConsumerWidget {
  const TakeOverFromTestSide({
    required this.workspace,
    required this.open,
    super.key,
  });

  final Workspace workspace;
  final Future<void> Function(String) open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Before the list is read, and where it cannot be, there is no way to show.
    final mine = ref.watch(myWorkspacesProvider).value;
    final test = mine == null ? null : otherSideOf(workspace, mine);
    if (workspace.isDevelopment || test == null || !test.isDevelopment) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child:
          ref
              .watch(myPermissionsProvider)
              .contains(WorkspacePermission.deployToProd)
          ? FeatureNeededHere(
              feature: WorkspaceFeature.deployments,
              button: (context, {required ready}) => OutlinedButton.icon(
                key: const ValueKey('setup-launch-deployment'),
                icon: const Icon(Icons.rocket_launch_outlined),
                label: Text(context.l10n.setupLaunchGoLiveConfirm),
                onPressed: ready ? () => open(Routes.deployment) : null,
              ),
            )
          : const NoWayLiveLine(NoWayLive.mayNotDeploy),
    );
  }
}

Future<bool> _confirmTakeOver(BuildContext context) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('setup-launch-confirm'),
        title: Text(context.l10n.setupLaunchGoLiveTitle),
        content: Text(context.l10n.setupLaunchGoLiveBody),
        actions: [
          TextButton(
            key: const ValueKey('setup-launch-confirm-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('setup-launch-confirm-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.setupLaunchGoLiveConfirm),
          ),
        ],
      ),
    ) ??
    false;
