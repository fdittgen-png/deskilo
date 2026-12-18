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
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/conversation.dart';
import '../../domain/member.dart';
import '../../domain/member_note.dart';
import '../../domain/member_note_refs.dart';
import '../../providers/conversation_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/conversation_avatar.dart';
import '../widgets/conversation_thread.dart';

/// The three kinds of answer.
enum _HitKind { person, group, message }

/// One answer: what it is, what it reads, and what a tap opens (none for a message with no thread).
typedef _Hit = ({_HitKind kind, String id, String title, String detail, Widget leading, VoidCallback? open});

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
      appBar: AppBar(leading: PageBackButton.fallback(context),
        title: AppSearchField(
          key: const ValueKey('message-search-field'),
          controller: _controller,
          autofocus: true,
          onChanged: _onChanged,
          hint: l10n.messageSearchHint,
          bare: true,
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
              : _results(l10n, people: people, groups: groups, messages: messages, names: names),
    );
  }

  // #4795 -- the results in a records table: the kind is a column and a chip, so the three never blur; cards on a
  // phone.
  Widget _results(
    AppLocalizations l10n, {
    required List<Member> people,
    required List<Conversation> groups,
    required List<MemberNote> messages,
    required Map<String, String> names,
  }) => Padding(
    padding: AppSpacing.gutterAll,
    child: RecordsTable<_Hit>(
      key: const ValueKey('message-search-results'),
      tableId: 'message-search',
      rows: [
        for (final m in people)
          (
            kind: _HitKind.person,
            id: m.id,
            title: names[m.id] ?? '',
            detail: '',
            leading: MemberAvatarByMember(memberId: m.id, name: names[m.id] ?? ''),
            open: () => _openWith(m.id),
          ),
        for (final c in groups)
          (
            kind: _HitKind.group,
            id: c.id,
            title: c.title ?? '',
            detail: l10n.conversationMemberCount(c.participantCount),
            leading: ConversationAvatar(
              conversationId: c.id,
              title: c.title ?? '',
              avatarPath: c.avatarPath,
            ),
            open: () => _openConversation(c.id),
          ),
        for (final note in messages)
          (
            kind: _HitKind.message,
            id: note.id,
            // #821 — labels, never raw reference tokens.
            title: notePlainText(note.body),
            detail:
                '${names[note.fromMemberId] ?? ''} · '
                '${appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(note.createdAt))}',
            leading: const Icon(Icons.chat_bubble_outline),
            // A message with no conversation is a pre-0125 note or an admin broadcast — it has no
            // thread to open, and a dead tap is worse than none: its line is shown disabled.
            open: note.conversationId == null
                ? null
                : () => _openConversation(note.conversationId!),
          ),
      ],
      keyOf: _keyOf,
      searchText: (h) => '${h.title} ${h.detail}',
      onOpen: (h) => h.open?.call(),
      empty: const SizedBox.shrink(),
      chips: [
        for (final kind in _HitKind.values)
          RecordChip(id: kind.name, label: _kindLabel(l10n, kind), keeps: (h) => h.kind == kind),
      ],
      columns: [
        RecordColumn(
          id: 'found',
          label: l10n.messageSearchColumnFound,
          flex: 4,
          hideable: false,
          cell: (_, h) => Row(
            children: [
              h.leading,
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  h.title,
                  key: ValueKey(_keyOf(h)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        RecordColumn(
          id: 'kind',
          label: l10n.myReservationsColumnKind,
          sortKey: (h) => h.kind.index,
          cell: (_, h) => Text(_kindLabel(l10n, h.kind)),
        ),
        RecordColumn(
          id: 'detail',
          label: l10n.exportColumnNameDetails,
          flex: 2,
          staysBeside: false,
          cell: (_, h) => Text(h.detail, overflow: TextOverflow.ellipsis),
        ),
      ],
      cardBuilder: (_, h) => ListTile(
        key: ValueKey(_keyOf(h)),
        leading: h.leading,
        title: Text(h.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [_kindLabel(l10n, h.kind), h.detail].where((part) => part.isNotEmpty).join(' · '),
        ),
        enabled: h.open != null,
      ),
    ),
  );

  /// The key of a result, by its kind: the recorder and the tests press it.
  static String _keyOf(_Hit h) => switch (h.kind) {
    _HitKind.person => 'search-person-${h.id}',
    _HitKind.group => 'search-group-${h.id}',
    _HitKind.message => 'search-message-${h.id}',
  };

  /// The label of a kind of result: the people, the groups, the messages.
  static String _kindLabel(AppLocalizations l10n, _HitKind kind) => switch (kind) {
    _HitKind.person => l10n.messageSearchPeople,
    _HitKind.group => l10n.messageSearchGroups,
    _HitKind.message => l10n.messagesTitle,
  };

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
