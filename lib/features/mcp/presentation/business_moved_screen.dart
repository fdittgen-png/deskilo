// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first page of a business this server has let go: where it is now, what that means for the person, and the ways on. It shows
// whatever functions the business has switched on, because the server let it go and nobody here can switch anything any more.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/business_move.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../providers/business_moved_providers.dart';
import 'widgets/moved_code.dart';
import 'widgets/moved_go_there.dart';

/// Where the selected business is now, for each of its members.
class BusinessMovedScreen extends ConsumerWidget {
  const BusinessMovedScreen({this.actions = const [], super.key});

  /// What stands in the bar beside the title: the way to the other businesses and to the own account.
  final List<Widget> actions;

  /// Goes on into what is left of the business here.
  void _lookInto(BuildContext context, WidgetRef ref, String workspaceId) {
    ref.read(lookedIntoProvider.notifier).add(workspaceId);
    context.go(kHomeAddress);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).settled;
    return Scaffold(
      appBar: pageBar(context, title: l10n.businessMovedTitle, actions: actions),
      body: workspace == null
          ? const LoadingView()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(workspace.name, style: Theme.of(context).textTheme.titleLarge),
                      ),
                      HelpDot(l10n.businessMovedTitle, anchor: HelpAnchor.workspaceMoved),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AsyncReadBody<BusinessMoved?>.part(
                    value: ref.watch(businessMovedProvider(workspace.id)),
                    onRetry: () => ref.read(readMovedAgainProvider)(workspace.id),
                    retryKey: const ValueKey('business-moved-retry'),
                    data: (moved) => moved == null ? Text(l10n.businessMovedNot) : _WhereNow(workspace.id, moved),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextButton(
                    key: const ValueKey('business-moved-look'),
                    onPressed: () => _lookInto(context, ref, workspace.id),
                    child: Text(l10n.businessMovedLook),
                  ),
                ],
              ),
            ),
    );
  }
}

/// The new server of the business and what the person can do.
class _WhereNow extends ConsumerWidget {
  const _WhereNow(this.workspaceId, this.moved);

  final String workspaceId;
  final BusinessMoved moved;

  /// Puts the address on the clipboard and says so.
  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: moved.address));
    if (context.mounted) AppSnack.success(context, context.l10n.kitCopied);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // the page of the move closes with its function, so the way to it is shown only while it opens
    final ownerPage =
        (ref.watch(myMemberProvider).settled?.isOwner ?? false) &&
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.businessesOnOtherServers);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.businessMovedTo(moved.name, moved.address, appFormatOf(context).date(moved.movedAt)),
          key: const ValueKey('business-moved-to'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.businessMovedMeans),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.businessMovedSignIn),
        const SizedBox(height: AppSpacing.md),
        MovedCode(workspaceId),
        const SizedBox(height: AppSpacing.md),
        if (moved.canOpen) ...[MovedGoThere(moved), const SizedBox(height: AppSpacing.sm)],
        OutlinedButton.icon(
          key: const ValueKey('business-moved-copy'),
          onPressed: () => _copy(context),
          icon: const Icon(Icons.copy_outlined),
          label: Text(l10n.businessMovedCopy),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          key: const ValueKey('business-moved-data'),
          onPressed: () => unawaited(context.push(Routes.meDataProfile)),
          child: Text(l10n.businessMovedData),
        ),
        if (ownerPage) ...[
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(
            key: const ValueKey('business-moved-owner'),
            onPressed: () => unawaited(context.push(Routes.businessMove)),
            child: Text(l10n.businessMoveTitle),
          ),
        ],
      ],
    );
  }
}
