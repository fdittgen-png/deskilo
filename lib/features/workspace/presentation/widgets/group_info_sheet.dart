// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/form_commit_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../directory/domain/group_details.dart';
import '../../../directory/providers/message_marks_providers.dart';
import '../../../directory/providers/messenger_providers.dart';
import '../../domain/conversation.dart';
import '../../domain/member.dart';
import '../../providers/conversation_providers.dart';
import '../../providers/conversation_whatsapp_places.dart';
import '../../providers/workspace_providers.dart';
import 'conversation_avatar.dart';

/// A group's roster (#687): who is in it, who runs it, and the ways in
/// and out.
///
/// Every action here is ALSO enforced server-side (0126), and the sheet
/// only hides what the server would refuse. Showing an admin control to
/// someone who cannot use it produces a tap, a refusal and no
/// explanation; hiding it is the explanation.
Future<void> showGroupInfoSheet(
  BuildContext context,
  WidgetRef ref, {
  required Conversation conversation,
}) =>
    showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (_) => _GroupInfoSheet(conversation: conversation),
    );

class _GroupInfoSheet extends ConsumerWidget {
  const _GroupInfoSheet({required this.conversation});

  final Conversation conversation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final names = ref.watch(memberNamesProvider).value ?? const {};
    final myMemberId = ref.watch(myMemberProvider).value?.id;
    final roster =
        ref.watch(conversationParticipantsProvider(conversation.id)).value ??
            const <ConversationParticipant>[];
    final iAmAdmin = roster
        .any((p) => p.memberId == myMemberId && p.isAdmin && p.isActive);
    final details = ref.watch(conversationDetailsProvider(conversation.id)).value;
    // Left participants are listed LAST and dimmed rather than dropped:
    // their messages are still in the thread above, and a name with no
    // row is a name nobody can place.
    final ordered = [
      for (final p in roster) if (p.isActive) p,
      for (final p in roster) if (!p.isActive) p,
    ];

    final media = MediaQuery.of(context);
    return SafeArea(
      child: SizedBox(
        height: media.size.height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.sm,
            ),
            child: Row(children: [
              ConversationAvatar(
                conversationId: conversation.id,
                title: conversation.title ?? '',
                avatarPath: conversation.avatarPath,
                radius: 24,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      conversation.title ??
                          (l10n.taxRefGroup),
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      l10n.conversationMemberCount(
                            ordered.where((p) => p.isActive).length,
                          ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (iAmAdmin)
                IconButton(
                  key: const ValueKey('group-rename'),
                  tooltip: l10n.groupRename,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _rename(context, ref),
                ),
              IconButton(
                key: const ValueKey('group-info-sheet-close'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]),
          ),
          if ((details?.description.isNotEmpty ?? false) || iAmAdmin)
            ListTile(
              key: const ValueKey('group-description'),
              leading: const Icon(Icons.notes_outlined),
              title: Text(
                (details?.description.isNotEmpty ?? false)
                    ? details!.description
                    : (l10n.groupDescriptionAdd),
                style: (details?.description.isNotEmpty ?? false)
                    ? null
                    : theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              onTap: iAmAdmin ? () => _editDescription(context, ref, details) : null,
            ),
          if (iAmAdmin) ...[_announceOnly(context, ref, details), ref.watch(conversationWhatsappPlacesProvider).choice(conversation.id)],
          if (iAmAdmin)
            ListTile(
              key: const ValueKey('group-add-people'),
              leading: const Icon(Icons.person_add_outlined),
              title: Text(l10n.conversationAddPeople),
              onTap: () => _addPeople(context, ref, roster),
            ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: ordered.length,
              itemBuilder: (context, index) {
                final p = ordered[index];
                final name = names[p.memberId] ?? '';
                return Opacity(
                  opacity: p.isActive ? 1 : 0.5,
                  child: ListTile(
                    key: ValueKey('group-member-${p.memberId}'),
                    leading:
                        MemberAvatarByMember(memberId: p.memberId, name: name),
                    title: Text(name),
                    // #695 — the roster is a list of people, so tapping
                    // one shows the person: their reservations, whether
                    // they are checked in right now, how to reach them.
                    onTap: () => openMemberProfile(
                      context,
                      ref,
                      memberId: p.memberId,
                    ),
                    subtitle: !p.isActive
                        ? Text(l10n.conversationLeft)
                        : p.isAdmin
                            ? Text(l10n.conversationAdmin)
                            : null,
                    // An admin cannot remove THEMSELVES here — that is
                    // leaving, and leaving carries the last-admin rule.
                    trailing: iAmAdmin &&
                            p.isActive &&
                            p.memberId != myMemberId
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              key: ValueKey('group-admin-${p.memberId}'),
                              tooltip: p.isAdmin
                                  ? (l10n.groupRemoveAdmin)
                                  : (l10n.groupMakeAdmin),
                              icon: Icon(p.isAdmin
                                  ? Icons.shield
                                  : Icons.shield_outlined),
                              onPressed: () => _setAdmin(
                                  context, ref, p.memberId, !p.isAdmin),
                            ),
                            TextButton(
                              key: ValueKey('group-remove-${p.memberId}'),
                              onPressed: () =>
                                  _remove(context, ref, p.memberId),
                              child:
                                  Text(l10n.conversationRemove),
                            ),
                          ])
                        : null,
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: AppSpacing.lgAll,
            child: TextButton.icon(
              key: const ValueKey('group-leave'),
              onPressed: () => _leave(context, ref),
              icon: Icon(Icons.logout, color: theme.colorScheme.error),
              label: Text(
                l10n.conversationLeave,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _addPeople(
    BuildContext context,
    WidgetRef ref,
    List<ConversationParticipant> roster,
  ) async {
    final l10n = context.l10n;
    final names = ref.read(memberNamesProvider).settled ?? const {};
    final present = {for (final p in roster) if (p.isActive) p.memberId};
    final candidates = [
      for (final m
          in ref.read(workspaceMembersProvider).settled ?? const <Member>[])
        if (m.status == MemberStatus.active &&
            !m.isKiosk &&
            !present.contains(m.id))
          m,
    ]..sort((a, b) => compareNames(names[a.id] ?? '', names[b.id] ?? ''));

    final picked = await showAppSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: candidates.isEmpty
            // Everyone is already in. Saying so beats an empty list that
            // reads as a loading failure.
            ? Padding(
                padding: AppSpacing.lgAll,
                child: Text(
                  l10n.newConversationNoMembers,
                ),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final m in candidates)
                    ListTile(
                      key: ValueKey('group-add-${m.id}'),
                      leading: MemberAvatarByMember(
                        memberId: m.id,
                        name: names[m.id] ?? '',
                      ),
                      title: Text(names[m.id] ?? ''),
                      onTap: () => Navigator.of(context).pop(m.id),
                    ),
                ],
              ),
      ),
    );
    if (picked == null || !context.mounted) return;
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'add participant failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref
          .read(workspaceRepositoryProvider)
          .addParticipant(conversation.id, picked),
    );
    _refresh(ref);
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    String memberId,
  ) async {
    final l10n = context.l10n;
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'remove participant failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref
          .read(workspaceRepositoryProvider)
          .removeParticipant(conversation.id, memberId),
    );
    _refresh(ref);
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    // Confirmed, like every other irreversible-feeling action here, and
    // the wording says what actually HAPPENS: "leave" alone reads like
    // it might delete the group for everyone.
    final go = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.conversationLeave),
        content: Text(
          l10n.conversationLeaveConfirm,
        ),
        actions: [
          TextButton(
            key: const ValueKey('group-info-sheet-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('group-leave-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.conversationLeave),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'leave conversation failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref
          .read(workspaceRepositoryProvider)
          .leaveConversation(conversation.id),
    );
    if (!context.mounted) return;
    _refresh(ref);
    // Out of the sheet AND out of the thread behind it: staying in a
    // conversation you just left is a screen that cannot refresh.
    Navigator.of(context)
      ..pop()
      ..pop();
  }

  Future<String?> _ask(
    BuildContext context, {
    required String title,
    required String initial,
    required int maxLength,
    int maxLines = 1,
    required Key fieldKey,
  }) {
    final controller = TextEditingController(text: initial);
    return showAppDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: AppTextField(
          key: fieldKey,
          controller: controller,
          label: '',
          autofocus: true,
          maxLength: maxLength,
          maxLines: maxLines,
          minLines: 1,
        ),
        actions: [
          TextButton(
            key: ValueKey('group-info-sheet-text-button-$maxLines'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('group-text-save'),
            onPressed: () => Navigator.of(dialog).pop(controller.text),
            child: Text(MaterialLocalizations.of(dialog).okButtonLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final title = await _ask(
      context,
      title: l10n.groupRenameTitle,
      initial: conversation.title ?? '',
      maxLength: TextLimits.conversationRename,
      fieldKey: const ValueKey('group-rename-field'),
    );
    if (title == null || title.trim().isEmpty || !context.mounted) return;
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'rename group failed',
      errorText: l10n.portalActionFailed,
      action: () => ref
          .read(workspaceRepositoryProvider)
          .setConversationMeta(conversation.id, title: title.trim()),
    );
    _refresh(ref);
  }

  Future<void> _editDescription(
    BuildContext context,
    WidgetRef ref,
    ConversationDetails? details,
  ) async {
    final l10n = context.l10n;
    final text = await _ask(
      context,
      title: l10n.groupDescriptionTitle,
      initial: details?.description ?? '',
      maxLength: TextLimits.conversationDescription,
      maxLines: 5,
      fieldKey: const ValueKey('group-description-field'),
    );
    if (text == null || !context.mounted) return;
    await _setDetails(
      context,
      ref,
      description: text,
      announceOnly: details?.announceOnly ?? false,
    );
  }

  /// #4795 -- saves the moment it changes: the task is not marked changed.
  Widget _announceOnly(BuildContext context, WidgetRef ref, ConversationDetails? details) {
    final l10n = context.l10n;
    return Padding(
      padding: AppSpacing.lgH,
      child: AppCommitSwitchRow(
        key: const ValueKey('group-announce-only'),
        title: l10n.groupAnnounceOnly,
        subtitle: l10n.groupAnnounceOnlyHint,
        value: details?.announceOnly ?? false,
        onCommit: (value) async => await _setDetails(
          context,
          ref,
          description: details?.description ?? '',
          announceOnly: value,
        )
            ? null
            : l10n.portalActionFailed,
      ),
    );
  }

  Future<bool> _setDetails(
    BuildContext context,
    WidgetRef ref, {
    required String description,
    required bool announceOnly,
  }) async {
    final l10n = context.l10n;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'group details failed',
      errorText: l10n.portalActionFailed,
      action: () => ref.read(messengerActionsProvider(source: ref.read(openBusinessSourceProvider))).setConversationDetails(
            conversation.id,
            description: description,
            announceOnly: announceOnly,
          ),
    );
    ref.invalidate(conversationDetailsProvider(conversation.id));
    return ok;
  }

  Future<void> _setAdmin(
    BuildContext context,
    WidgetRef ref,
    String memberId,
    bool admin,
  ) async {
    final l10n = context.l10n;
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'set participant admin failed',
      errorText: l10n.portalActionFailed,
      action: () => ref
          .read(messengerActionsProvider(source: ref.read(openBusinessSourceProvider)))
          .setParticipantAdmin(conversation.id, memberId, admin: admin),
    );
    _refresh(ref);
  }

  void _refresh(WidgetRef ref) => ref
    ..invalidate(conversationParticipantsProvider(conversation.id))
    ..invalidate(conversationsProvider);
}
