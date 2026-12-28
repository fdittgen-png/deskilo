// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page behind the QR code of a WhatsApp group. It asks the server each time whether the group is meant for the person, so a print
// stays right when the link is replaced, and shows nobody else anything of the group.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/whatsapp_group.dart';
import '../../domain/whatsapp_group_refusal.dart';
import '../../providers/whatsapp_group_providers.dart';
import '../widgets/whatsapp_group_actions.dart';

/// One WhatsApp group for the person who scanned its code.
class WhatsappGroupPage extends ConsumerWidget {
  const WhatsappGroupPage({super.key, required this.groupId, required this.workspaceId});

  final String groupId;

  /// The business the code names.
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final key = (workspaceId: workspaceId, groupId: groupId);
    final read = ref.watch(openedWhatsappGroupProvider(key));
    return Scaffold(
      appBar: pageBar(context, title: l10n.whatsappGroupPageTitle),
      body: switch (read) {
        AsyncValue(isLoading: true) => const LoadingView(),
        AsyncData(value: final group) => _Group(workspaceId: workspaceId, group: group),
        // #4414 kept: a refusal is no failed read, and it is the same sentence for a group that is not for them, off or gone
        AsyncError(error: WhatsappGroupRefused()) => EmptyState(
          key: const ValueKey('whatsapp-group-not-for-you'),
          icon: Icons.groups_outlined,
          title: l10n.whatsappGroupNotForYou,
        ),
        AsyncError(:final error) => ReadFailureBanner(
          error: error,
          retryKey: const ValueKey('whatsapp-group-again'),
          onRetry: () => ref.invalidate(openedWhatsappGroupProvider(key)),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

/// What the page shows of a group that is meant for the person: its name, what it is for, the way in, and what they can say of it.
class _Group extends ConsumerWidget {
  const _Group({required this.workspaceId, required this.group});

  final String workspaceId;
  final OpenedWhatsappGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final actions = WhatsappGroupActions(context, ref, workspaceId);
    final mine = ref.watch(myWhatsappGroupsProvider(workspaceId)).value?.where((g) => g.id == group.id).firstOrNull;
    final joined = mine?.joined ?? false, broken = mine?.broken ?? false;
    return ListView(
      padding: AppSpacing.xlAll,
      children: [
        Text(group.name, style: text.headlineSmall),
        if (group.purpose.isNotEmpty) ...[const SizedBox(height: AppSpacing.sm), Text(group.purpose, style: text.bodyLarge)],
        const SizedBox(height: AppSpacing.xl),
        FilledButton.icon(
          key: const ValueKey('whatsapp-group-open'),
          onPressed: () => actions.join(group.id),
          icon: const Icon(Icons.open_in_new),
          label: Text(l10n.whatsappGroupOpen),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.whatsappGroupNumberSeen, style: text.bodySmall),
        const SizedBox(height: AppSpacing.xl),
        if (joined) Text(l10n.whatsappGroupJoinedMark, style: text.bodyMedium),
        OutlinedButton(
          key: const ValueKey('whatsapp-group-joined'),
          onPressed: () => actions.sayJoined(group.id, joined: !joined),
          child: Text(joined ? l10n.whatsappGroupMenuNotJoined : l10n.whatsappGroupMenuJoined),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          key: const ValueKey('whatsapp-group-broken'),
          onPressed: () => actions.sayBroken(group.id, broken: !broken, linkVersion: group.linkVersion),
          child: Text(broken ? l10n.whatsappGroupMenuBrokenBack : l10n.whatsappGroupMenuBroken),
        ),
      ],
    );
  }
}
