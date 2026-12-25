// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_commit_controls.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../domain/account_group.dart';
import '../../domain/account_rows_from_json.dart';
import '../../providers/directory_providers.dart';
import '../../providers/message_marks_providers.dart';
import '../../providers/messenger_providers.dart';
import 'refusal_text.dart';

/// A group of people (0384): who is in it, who runs it, and the ways in and
/// out. Everything is also enforced by the server; the sheet only hides what
/// it would refuse.
///
/// Answers `true` when the person left the group, so the thread behind the
/// sheet can close with it.
Future<bool?> showAccountGroupSheet(BuildContext context, String groupId) =>
    showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => _GroupSheet(groupId: groupId),
    );

class _GroupSheet extends ConsumerWidget {
  const _GroupSheet({required this.groupId});
  final String groupId;

  Future<bool> _run(
    BuildContext context,
    WidgetRef ref,
    String what,
    Future<void> Function() action,
  ) async {
    final l10n = context.l10n;
    final ok = await runMessenger(
      context,
      message: what,
      errorText: l10n.portalActionFailed,
      action: action,
    );
    ref
      ..invalidate(accountGroupInfoProvider(groupId))
      ..invalidate(accountGroupMembersProvider(groupId))
      ..invalidate(groupSharedWorkspacesProvider(groupId))
      ..invalidate(messengerInboxProvider);
    return ok;
  }

  /// #4795 -- saves the moment it changes: the task is not marked changed.
  Widget _announceOnly(BuildContext context, WidgetRef ref, bool value) {
    final l10n = context.l10n;
    return Padding(
      padding: AppSpacing.lgH,
      child: AppCommitSwitchRow(
        key: const ValueKey('agroup-announce-only'),
        title: l10n.groupAnnounceOnly,
        subtitle: l10n.groupAnnounceOnlyHint,
        value: value,
        onCommit: (v) async => await _run(context, ref, 'group announce failed',
                () => ref.read(messengerActionsProvider()).setGroupMeta(groupId, announceOnly: v))
            ? null
            : l10n.portalActionFailed,
      ),
    );
  }

  Future<String?> _ask(BuildContext context, String title, String initial,
      int maxLength, Key key, {int maxLines = 1}) {
    final controller = TextEditingController(text: initial);
    return showAppDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: key,
          controller: controller,
          autofocus: true,
          maxLength: maxLength,
          maxLines: maxLines,
          minLines: 1,
        ),
        actions: [
          TextButton(
            key: const ValueKey('agroup-text-cancel'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('agroup-text-save'),
            onPressed: () => Navigator.of(dialog).pop(controller.text),
            child: Text(MaterialLocalizations.of(dialog).okButtonLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _addPeople(BuildContext context, WidgetRef ref) async {
    final picked = await showTask<String>(
      context,
      size: TaskSize.standard,
      builder: (_) => const _PeoplePicker(),
    );
    if (picked == null || !context.mounted) return;
    await _run(context, ref, 'add group member failed',
        () => ref.read(messengerActionsProvider()).addGroupMember(groupId, picked));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final info = ref.watch(accountGroupInfoProvider(groupId)).value;
    final members = ref.watch(accountGroupMembersProvider(groupId)).value ?? const [];
    final admin = info?.iAmAdmin ?? false;
    final actions = ref.read(messengerActionsProvider());
    return MeSheet(
      title: info?.title ?? '',
      face: const MeFace.group(),
      about: Text(l10n.conversationMemberCount(members.length)),
      closeKey: const ValueKey('agroup-close'),
      fills: true,
      tools: [
        if (admin)
          IconButton(
            key: const ValueKey('agroup-rename'),
            tooltip: l10n.groupRename,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final t = await _ask(context, l10n.groupRenameTitle,
                  info?.title ?? '', 60, const ValueKey('agroup-rename-field'));
              if (t == null || t.trim().isEmpty || !context.mounted) return;
              await _run(context, ref, 'rename group failed',
                  () => actions.setGroupMeta(groupId, title: t));
            },
          ),
      ],
      child: Column(
        children: [
          if ((info?.description.isNotEmpty ?? false) || admin)
            ListTile(
              key: const ValueKey('agroup-description'),
              leading: const Icon(Icons.notes_outlined),
              title: Text((info?.description.isNotEmpty ?? false)
                  ? info!.description
                  : (l10n.groupDescriptionAdd)),
              onTap: admin
                  ? () async {
                      final t = await _ask(
                          context,
                          l10n.groupDescriptionTitle,
                          info?.description ?? '',
                          500,
                          const ValueKey('agroup-description-field'),
                          maxLines: 5);
                      if (t == null || !context.mounted) return;
                      await _run(context, ref, 'group description failed',
                          () => actions.setGroupMeta(groupId, description: t));
                    }
                  : null,
            ),
          if (admin)
            _announceOnly(context, ref, info?.announceOnly ?? false),
          if (admin)
            ListTile(
              key: const ValueKey('agroup-add-people'),
              leading: const Icon(Icons.person_add_outlined),
              title: Text(l10n.conversationAddPeople),
              onTap: () => _addPeople(context, ref),
            ),
          MeHeading(l10n.groupPeople),
          Expanded(
            child: ListView(
              children: [
                for (final m in members)
                  MeEntry(
                    key: ValueKey('agroup-member-${m.userId}'),
                    face: MeFace.person(m.name),
                    title: m.name,
                    lines: [if (m.isAdmin) Text(l10n.conversationAdmin)],
                    button: admin && !_isMe(ref, m)
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              key: ValueKey('agroup-admin-${m.userId}'),
                              tooltip: m.isAdmin
                                  ? (l10n.groupRemoveAdmin)
                                  : (l10n.groupMakeAdmin),
                              icon: Icon(m.isAdmin ? Icons.shield : Icons.shield_outlined),
                              onPressed: () => _run(context, ref, 'group admin failed',
                                  () => actions.setGroupAdmin(groupId, m.userId, admin: !m.isAdmin)),
                            ),
                            TextButton(
                              key: ValueKey('agroup-remove-${m.userId}'),
                              onPressed: () => _run(context, ref, 'remove group member failed',
                                  () => actions.removeGroupMember(groupId, m.userId)),
                              child: Text(l10n.conversationRemove),
                            ),
                          ])
                        : null,
                  ),
              ],
            ),
          ),
          Padding(
            padding: AppSpacing.lgAll,
            child: TextButton.icon(
              key: const ValueKey('agroup-leave'),
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              icon: const Icon(Icons.logout),
              label: Text(l10n.conversationLeave),
              onPressed: () async {
                final go = await showAppDialog<bool>(
                  context: context,
                  builder: (dialog) => AlertDialog(
                    title: Text(l10n.conversationLeave),
                    content: Text(l10n.conversationLeaveConfirm),
                    actions: [
                      TextButton(
                        key: const ValueKey('agroup-leave-cancel'),
                        onPressed: () => Navigator.of(dialog).pop(false),
                        child: Text(l10n.commonCancel),
                      ),
                      FilledButton(
                        key: const ValueKey('agroup-leave-confirm'),
                        onPressed: () => Navigator.of(dialog).pop(true),
                        child: Text(l10n.conversationLeave),
                      ),
                    ],
                  ),
                );
                if (go != true || !context.mounted) return;
                await _run(context, ref, 'leave group failed',
                    () => actions.leaveGroup(groupId));
                if (context.mounted) Navigator.of(context).pop(true);
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Whether a roster row is me: the roster names no ids of mine, so the
  /// sheet compares against the person the account answers as.
  bool _isMe(WidgetRef ref, GroupMember m) => m.userId == ref.read(authStateProvider).value;
}

/// Picks one person among those who can be found (`accountContacts`).
class _PeoplePicker extends ConsumerStatefulWidget {
  const _PeoplePicker();

  @override
  ConsumerState<_PeoplePicker> createState() => _PeoplePickerState();
}

class _PeoplePickerState extends ConsumerState<_PeoplePicker> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final results = _query.isEmpty
        ? const AsyncData<List<AccountPersonRow>>([])
        : ref.watch(accountContactsProvider(_query));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('people-picker-search'),
              controller: _search,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.portalFindPeople,
                suffixIcon: IconButton(
                  key: const ValueKey('people-picker-go'),
                  tooltip: l10n.portalFindPeople,
                  icon: const Icon(Icons.search),
                  onPressed: () => setState(() => _query = _search.text.trim()),
                ),
              ),
              onSubmitted: (v) => setState(() => _query = v.trim()),
            ),
            Flexible(
              child: switch (results) {
                AsyncData(value: final people) => ListView(
                    shrinkWrap: true,
                    children: [
                      for (final p in people)
                        MeEntry(
                          key: ValueKey('people-picker-${p.id}'),
                          face: MeFace.person(p.name),
                          title: p.name,
                          onTap: () => Navigator.of(context).pop(p.id),
                        ),
                    ],
                  ),
                _ => const SizedBox.shrink(),
              },
            ),
          ],
        ),
      ),
    );
  }
}
