// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups meant for a person, above the directory: one line for each.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../domain/whatsapp_group.dart';
import '../../providers/whatsapp_group_providers.dart';
import 'whatsapp_group_actions.dart';

/// The groups of [workspaceId] meant for the person; nothing where there is none, and a way to ask again after a failed read.
class MyWhatsappGroups extends ConsumerWidget {
  const MyWhatsappGroups({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(myWhatsappGroupsProvider(workspaceId));
    return switch (read) {
      AsyncValue(value: final groups?) => groups.isEmpty
          ? const SizedBox.shrink()
          : Card(
              key: const ValueKey('directory-group'),
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.screenGutter, vertical: AppSpacing.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (final group in groups) _GroupLine(workspaceId: workspaceId, group: group, alone: groups.length == 1)],
              ),
            ),
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('whatsapp-groups-again'),
        onRetry: () => ref.invalidate(myWhatsappGroupsProvider(workspaceId)),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// One group: a tap goes into it, the menu holds what the person can say of it. One they are in stands smaller.
class _GroupLine extends ConsumerWidget {
  const _GroupLine({required this.workspaceId, required this.group, required this.alone});

  final String workspaceId;
  final MyWhatsappGroup group;

  /// The only group of the person: the line says what it always said, and the name under it.
  final bool alone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final actions = WhatsappGroupActions(context, ref, workspaceId);
    final under = switch (group) {
      MyWhatsappGroup(joined: true) => alone ? group.name : null,
      _ when alone => group.name,
      MyWhatsappGroup(purpose: '') => null,
      _ => group.purpose,
    };
    return ListTile(
      key: ValueKey('whatsapp-group-${group.id}'), // recorder-key: one for each group
      dense: group.joined,
      leading: Icon(
        group.joined ? Icons.check_circle_outline : Icons.groups_outlined,
        semanticLabel: group.joined ? l10n.whatsappGroupJoinedMark : null,
      ),
      title: Text(alone ? l10n.directoryOpenGroup : group.name),
      subtitle: under == null ? null : Text(under),
      onTap: () => actions.join(group.id),
      trailing: PageMoreMenu(
        entries: [
          PageMoreEntry(
            key: ValueKey('whatsapp-group-joined-${group.id}'),
            label: group.joined ? l10n.whatsappGroupMenuNotJoined : l10n.whatsappGroupMenuJoined,
            onSelected: () => actions.sayJoined(group.id, joined: !group.joined),
          ),
          PageMoreEntry(
            key: ValueKey('whatsapp-group-broken-${group.id}'),
            label: group.broken ? l10n.whatsappGroupMenuBrokenBack : l10n.whatsappGroupMenuBroken,
            onSelected: () => actions.sayBroken(group.id, broken: !group.broken, linkVersion: group.linkVersion),
          ),
        ],
      ),
    );
  }
}
