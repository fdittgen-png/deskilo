// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/business_server_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/messenger.dart';
import '../../providers/messenger_providers.dart';
import '../directory_pages.dart';
import 'context_thread_screen.dart';

/// #1824 — the way into the space's Inquiries view, in the space's own
/// inbox. Shown to its hosts (owners and admins) while the workspace has
/// `spaceInquiries` on; the server answers only its real host roster.
class SpaceInquiriesEntry extends ConsumerWidget {
  const SpaceInquiriesEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.spaceInquiries);
    final me = ref.watch(myMemberProvider).value;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (!on ||
        workspace == null ||
        !(me?.isOwner == true || me?.isAdmin == true)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return TextButton.icon(
      key: const ValueKey('space-inquiries-entry'),
      onPressed: () => spaceInquiriesPage.open<void>(
        context,
        SpaceInquiriesScreen(
          workspaceId: workspace.id,
          workspaceName: workspace.name,
        ),
      ),
      icon: const Icon(Icons.support_agent_outlined),
      label: Text(l10n.messengerInquiriesTitle),
    );
  }
}

/// The inquiries outside people wrote to this space, newest first.
class SpaceInquiriesScreen extends ConsumerWidget {
  const SpaceInquiriesScreen({
    super.key,
    required this.workspaceId,
    required this.workspaceName,
  });

  final String workspaceId;
  final String workspaceName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final provider = workspaceInquiriesProvider(workspaceId);
    final inquiries = ref.watch(provider);
    return MePage(
      key: const ValueKey('space-inquiries'),
      title: l10n.messengerInquiriesTitle,
      about: Text(workspaceName),
      child: switch (inquiries) {
        AsyncData(value: final list) when list.isEmpty => MeNothing(
          key: const ValueKey('space-inquiries-empty'),
          icon: Icons.support_agent_outlined,
          text: l10n.messengerInquiriesEmpty,
        ),
        AsyncData(value: final list) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(provider),
          child: ListView(
            padding: MePage.listPadding(context),
            children: [
              for (final inquiry in list)
                MeEntry(
                  key: ValueKey('space-inquiry-${inquiry.id}'),
                  hue: MeTokens.of(context).sourceHueOf(workspaceId),
                  strong: inquiry.unread > 0,
                  face: MeFace.person(inquiry.requesterName),
                  title: l10n.messengerInquiryFrom(inquiry.requesterName),
                  corner: Text(format.date(inquiry.lastAt), style: Theme.of(context).textTheme.bodySmall),
                  lines: [
                    Row(
                      spacing: MeSpace.s2,
                      children: [
                        Expanded(child: Text(inquiry.lastBody, maxLines: 2, overflow: TextOverflow.ellipsis)),
                        if (inquiry.unread > 0) Badge.count(count: inquiry.unread),
                      ],
                    ),
                  ],
                  onTap: () async {
                    await contextThreadPage.open<void>(
                      context,
                      ContextThreadScreen(
                        kind: MessageContextKind.inquiryIn,
                        contextId: inquiry.id,
                        source: ref.read(businessSourceProvider(workspaceId)),
                        workspaceId: workspaceId,
                        business: workspaceId,
                        title: inquiry.requesterName,
                        subtitle: l10n.messengerContextInquiryIn(workspaceName),
                      ),
                    );
                    ref.invalidate(provider);
                  },
                ),
            ],
          ),
        ),
        AsyncError(:final error) => Align(
          alignment: Alignment.topCenter,
          child: ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('space-inquiries-retry'),
            onRetry: () => ref.invalidate(provider),
          ),
        ),
        _ => const LoadingView(),
      },
    );
  }
}
