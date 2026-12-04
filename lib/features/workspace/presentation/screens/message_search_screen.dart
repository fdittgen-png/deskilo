// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/debouncer.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../domain/conversation.dart';
import '../../domain/member.dart';
import '../../domain/member_note.dart';
import '../../domain/member_note_refs.dart';
import '../../providers/conversation_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/conversation_avatar.dart';
import '../widgets/conversation_thread.dart';

/// Searching the messaging centre (#687): people, groups and message
/// text in one field.
///
/// ONE field, three kinds of answer, because "find that thing about the
/// invoice" and "find Alex" are the same impulse and nobody wants to
/// choose a category first. Results are grouped and labelled so the
/// three never blur: a person opens their thread, a group opens the
/// group, a message opens the conversation it is in.
///
/// The message half runs on the 0125 full-text index with a PREFIX
/// query — nobody finishes a word before expecting results.
class _MessageSearchScreen extends ConsumerStatefulWidget {
  const _MessageSearchScreen();

  @override
  ConsumerState<_MessageSearchScreen> createState() =>
      _MessageSearchScreenState();
}

class _MessageSearchScreenState extends ConsumerState<_MessageSearchScreen> {
  final _controller = TextEditingController();
  final _debounce = Debouncer();

  /// What the SERVER is asked. Separate from the field's text so every
  /// keystroke does not become a query: the field updates instantly, the
  /// search follows once typing pauses.
  String _query = '';

  @override
  void dispose() {
    _debounce.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    // People and groups filter locally and instantly — they are already
    // in memory. Only the message search waits.
    setState(() {});
    _debounce.run(() {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final typed = foldForSearch(_controller.text.trim());
    final names = ref.watch(memberNamesProvider).value ?? const {};
    final me = ref.watch(myMemberProvider).value;
    final conversations = ref.watch(conversationsProvider).value ?? const [];

    final people = typed.isEmpty
        ? const <Member>[]
        : [
            for (final m
                in ref.watch(workspaceMembersProvider).value ?? const <Member>[])
              if (m.id != me?.id &&
                  m.status == MemberStatus.active &&
                  !m.isKiosk &&
                  foldForSearch(names[m.id] ?? '').contains(typed))
                m,
          ];
    final groups = typed.isEmpty
        ? const <Conversation>[]
        : [
            for (final c in conversations)
              if (c.isGroup && foldForSearch(c.title ?? '').contains(typed))
                c,
          ];
    final messages = _query.isEmpty
        ? const <MemberNote>[]
        : ref.watch(messageSearchProvider(_query)).value ?? const <MemberNote>[];

    final nothing =
        typed.isNotEmpty && people.isEmpty && groups.isEmpty && messages.isEmpty;

    return Scaffold(
      appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: TextField(
          key: const ValueKey('message-search-field'),
          controller: _controller,
          autofocus: true,
          onChanged: _onChanged,
          decoration: InputDecoration(
            hintText: l10n.messageSearchHint,
            border: InputBorder.none,
          ),
        ),
      ),
      body: typed.isEmpty
          ? Center(
              child: Padding(
                padding: AppSpacing.lgAll,
                child: Text(
                  l10n.messageSearchPrompt,
                  key: const ValueKey('message-search-prompt'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            )
          : nothing
              ? Center(
                  child: Text(
                    l10n.messageSearchNothing,
                    key: const ValueKey('message-search-nothing'),
                    style: theme.textTheme.bodySmall,
                  ),
                )
              : ListView(
                  key: const ValueKey('message-search-results'),
                  children: [
                    if (people.isNotEmpty)
                      _header(l10n.messageSearchPeople),
                    for (final m in people)
                      ListTile(
                        key: ValueKey('search-person-${m.id}'),
                        leading: MemberAvatarByMember(
                          memberId: m.id,
                          name: names[m.id] ?? '',
                        ),
                        title: Text(names[m.id] ?? ''),
                        onTap: () => _openWith(m.id),
                      ),
                    if (groups.isNotEmpty)
                      _header(l10n.messageSearchGroups),
                    for (final c in groups)
                      ListTile(
                        key: ValueKey('search-group-${c.id}'),
                        leading: ConversationAvatar(
                          conversationId: c.id,
                          title: c.title ?? '',
                          avatarPath: c.avatarPath,
                        ),
                        title: Text(c.title ?? ''),
                        subtitle: Text(
                          l10n.conversationMemberCount(c.participantCount),
                        ),
                        onTap: () => _openConversation(c.id),
                      ),
                    if (messages.isNotEmpty)
                      _header(l10n.messagesTitle),
                    for (final note in messages)
                      ListTile(
                        key: ValueKey('search-message-${note.id}'),
                        leading: const Icon(Icons.chat_bubble_outline),
                        title: Text(
                          // #821 — labels, never raw reference tokens.
                          notePlainText(note.body),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${names[note.fromMemberId] ?? ''} · '
                          '${appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(note.createdAt))}',
                        ),
                        // A message with no conversation is a pre-0125
                        // note or an admin broadcast — it has no thread
                        // to open, and a dead tap is worse than none.
                        enabled: note.conversationId != null,
                        onTap: note.conversationId == null
                            ? null
                            : () => _openConversation(note.conversationId!),
                      ),
                  ],
                ),
    );
  }

  Widget _header(String text) => SectionHeading(
        text,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xs,
        ),
        style: Theme.of(context)
            .textTheme
            .labelMedium
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      );

  /// A PERSON opens the thread with them, creating it if this is the
  /// first word — which is the whole point of finding them here.
  Future<void> _openWith(String memberId) async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final id = await ref
        .read(workspaceRepositoryProvider)
        .openDirectConversation(workspace.id, otherMemberId: memberId);
    if (!mounted) return;
    await _openConversation(id);
  }

  Future<void> _openConversation(String conversationId) async {
    await showConversationThread(context, ref, conversationId: conversationId);
    if (mounted) ref.invalidate(conversationsProvider);
  }
}
