// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/messaging_windows.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/presentation/widgets/conversation_thread.dart' show showConversationThread;
import '../../domain/inbox_composition.dart';
import '../../domain/inbox_sources.dart';
import '../../domain/messenger.dart';
import '../../providers/inbox_marks.dart';
import '../../providers/messenger_providers.dart';
import 'foreground_poll.dart';
import 'inbox_header.dart';
import 'inbox_message_matches.dart';
import 'open_inbox_entry.dart';

/// #1824 — Me › Messages: every conversation I take part in, on every
/// server I connected, in ONE list — each labelled with its context, the
/// server named only when it is not this one, unread counted per row.
///
/// A body, not a screen: the Me shell owns the app bar around it.
class UnifiedInboxView extends ConsumerStatefulWidget {
  const UnifiedInboxView({
    super.key,
    this.onOpen,
    this.selected,
    this.requestsInHeader = false,
  });

  /// Opens a row in the messenger's own pane; without it a row opens its
  /// thread as a page of its own.
  final ValueChanged<InboxEntry>? onOpen;

  /// The [InboxEntry.key] of the conversation the pane shows.
  final String? selected;

  /// The message requests are reached from the header's labelled count
  /// rather than a card above the list.
  final bool requestsInHeader;

  @override
  ConsumerState<UnifiedInboxView> createState() => _UnifiedInboxState();
}

class _UnifiedInboxState extends ConsumerState<UnifiedInboxView> {
  InboxView _view = InboxView.all;
  bool get _unreadOnly => _view == InboxView.unread;
  bool get _archived => _view == InboxView.archived;
  bool _searching = false;
  String _query = '';

  /// The inbox is read again only while it is on screen and the app in the
  /// foreground; shown again, one read catches up.
  late final ForegroundPoll _poll = ForegroundPoll(
    period: ref.read(messagingWindowsProvider).inboxPoll,
    onTick: _reread,
    onResume: _reread,
  );

  void _reread() {
    if (mounted) ref.invalidate(messengerInboxProvider);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _poll.setShown(shown: TickerMode.valuesOf(context).enabled);
  }

  @override
  void dispose() {
    _poll.dispose();
    super.dispose();
  }

  void _open(BuildContext context, InboxEntry entry) {
    final open = widget.onOpen;
    if (open != null) {
      open(entry);
    } else {
      unawaited(openInboxEntry(context, ref, entry));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inbox = ref.watch(messengerInboxProvider);
    final servers = ref.watch(serverLabelsProvider).value ?? const {};
    final unread = inbox.value?.unread ?? 0;
    return Material(
      type: MaterialType.transparency,
      child: Column(
        key: const ValueKey('unified-inbox'),
        children: [
          InboxHeader(
            view: _view,
            unread: unread,
            searching: _searching,
            requests: widget.requestsInHeader,
            onView: (view) => setState(() => _view = view),
            onSearch: () => setState(() {
              _searching = !_searching;
              if (!_searching) _query = '';
            }),
          ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              child: AppSearchField(
                fieldKey: const ValueKey('unified-inbox-search-field'),
                clearKey: const ValueKey('unified-inbox-search-clear'),
                autofocus: true,
                hint: l10n.messageSearchTitle,
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
          Expanded(
            child: switch (inbox) {
              // #2556 — nothing read yet from any source: still loading,
              // never an empty inbox.
              AsyncData(value: ComposedInbox(:final entries, :final reading))
                  when entries.isEmpty && reading =>
                const LoadingView(),
              AsyncData(value: final value) => _list(
                context,
                value,
                servers,
                l10n,
              ),
              AsyncError(:final error) => Center(
                child: ReadFailureBanner(
                  error: error,
                  retryKey: const ValueKey('unified-inbox-retry'),
                  onRetry: () => ref.invalidate(messengerInboxProvider),
                ),
              ),
              _ => const LoadingView(),
            },
          ),
        ],
      ),
    );
  }

  Widget _list(
    BuildContext context,
    UnifiedInbox inbox,
    Map<String, String> servers,
    AppLocalizations l10n,
  ) {
    final marks = ref.watch(inboxMarksProvider);
    // A workspace conversation's pin / archive are the server's (0386); every
    // other kind keeps this device's marks.
    bool pinnedOf(InboxEntry e) =>
        e.flags?.pinned ?? marks.pinned.contains(e.key);
    bool archivedOf(InboxEntry e) =>
        e.flags?.archived ?? marks.archived.contains(e.key);
    final needle = foldForSearch(_query.trim());
    bool matches(InboxEntry e) =>
        needle.isEmpty ||
        foldForSearch(e.title).contains(needle) ||
        foldForSearch(e.lastBody).contains(needle) ||
        foldForSearch(e.workspaceName).contains(needle);
    // Pinned first, then newest activity (the merge already sorts by it).
    final shown = [
      for (final e in inbox.entries)
        if (archivedOf(e) == _archived &&
            (!_unreadOnly || e.unread > 0) &&
            matches(e))
          e,
    ]..sort((a, b) {
        final pa = pinnedOf(a) ? 0 : 1;
        final pb = pinnedOf(b) ? 0 : 1;
        return pa.compareTo(pb);
      });
    final before = _sourceStates(inbox, l10n);
    final after = [
      // #5153 -- under its own matches, the older messages that hold the words.
      if (needle.isNotEmpty)
        InboxMessageMatches(
          query: _query,
          conversationsMatched: shown.isNotEmpty,
          onOpen: (id) => _openConversation(context, inbox, id),
        ),
      ..._showOlder(inbox, l10n),
    ];
    // Searching, "nothing found" is the matches' own to say.
    final empty = shown.isEmpty && needle.isEmpty ? 1 : 0;
    // Built as they scroll in: one row per conversation, nothing fetched
    // for a row that is not on screen.
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(messengerInboxProvider),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView.builder(
            key: const ValueKey('unified-inbox-list'),
            padding: AppSpacing.gutterAll,
            itemCount: before.length + empty + shown.length + after.length,
            itemBuilder: (context, index) {
              if (index < before.length) return before[index];
              index -= before.length;
              if (index < empty) {
                return Padding(
                  padding: AppSpacing.lgAll,
                  child: Text(
                    _unreadOnly
                        ? l10n.inboxNoUnread
                        : _archived
                        ? l10n.inboxNoArchived
                        : l10n.messagesEmpty,
                    key: const ValueKey('unified-inbox-empty'),
                    textAlign: TextAlign.center,
                  ),
                );
              }
              index -= empty;
              if (index >= shown.length) return after[index - shown.length];
              final entry = shown[index];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (index > 0) const Divider(height: 1),
                  InboxListRow(
                    entry: entry,
                    servers: servers,
                    pinned: pinnedOf(entry),
                    selected: entry.key == widget.selected,
                    onOpen: () => _open(context, entry),
                    marks: _marks(context, entry),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// #5153 -- a found message opens its conversation: the inbox's row of it when there is one, else its thread.
  void _openConversation(BuildContext context, UnifiedInbox inbox, String conversationId) {
    final entry = inbox.entries
        .where((e) => e.kind == MessageContextKind.space && e.source.isEmpty && e.contextId == conversationId)
        .firstOrNull;
    if (entry != null) return _open(context, entry);
    unawaited(showConversationThread(context, ref, conversationId: conversationId));
  }

  /// #2556 — the next page of every source that has more.
  List<Widget> _showOlder(UnifiedInbox inbox, AppLocalizations l10n) => [
        if (inbox case ComposedInbox(hasMore: true, :final loadingMore))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Center(
              child: TextButton(
                key: const ValueKey('inbox-show-older'),
                onPressed: loadingMore
                    ? null
                    : () => ref.read(messengerInboxProvider.notifier).more(),
                child: Text(l10n.inboxShowOlder),
              ),
            ),
          ),
      ];

  /// #2556 — one line per source that did not answer, by the name the
  /// person knows it by: failed (Try again reads it alone again) or
  /// unavailable with this sign-in. A source that answered says nothing.
  List<Widget> _sourceStates(UnifiedInbox inbox, AppLocalizations l10n) {
    String nameOf(InboxSlot slot) => slot.label.isNotEmpty
        ? slot.label
        : slot.role == InboxSourceRole.personalHome
            ? l10n.inboxSourcePersonal
            : l10n.inboxSourceWorkspaces;
    final failed = <String, List<InboxSlot>>{};
    final unavailable = <String, List<InboxSlot>>{};
    final sources = inbox is ComposedInbox ? inbox.sources : const <InboxSlot>[];
    for (final slot in sources) {
      final into = switch (slot.state) {
        InboxSlotState.failed => failed,
        InboxSlotState.unavailable => unavailable,
        _ => null,
      };
      (into?[nameOf(slot)] ??= [])?.add(slot);
    }
    void retry(List<InboxSlot> slots) {
      final notifier = ref.read(messengerInboxProvider.notifier);
      for (final slot in slots) {
        notifier.retry(slot.key);
      }
    }
    return [
      // A plain merge (no sources) names the servers that did not answer.
      if (inbox.unavailable.isNotEmpty)
        ListTile(
          key: const ValueKey('unified-inbox-unavailable'),
          leading: const Icon(Icons.cloud_off_outlined),
          title: Text(
            l10n.messengerInboxUnavailable(inbox.unavailable.join(', ')),
          ),
          onTap: () => ref.invalidate(messengerInboxProvider),
        ),
      for (final MapEntry(key: name, value: slots) in failed.entries)
        ListTile(
          key: ValueKey('inbox-source-failed-$name'),
          leading: const Icon(Icons.error_outline),
          title: Text(l10n.inboxSourceFailed(name)),
          trailing: TextButton(
            key: ValueKey('inbox-source-retry-$name'),
            onPressed: () => retry(slots),
            child: Text(l10n.commonRetry),
          ),
        ),
      for (final MapEntry(key: name, value: slots) in unavailable.entries)
        ListTile(
          key: ValueKey('inbox-source-unavailable-$name'),
          leading: const Icon(Icons.cloud_off_outlined),
          title: Text(l10n.inboxSourceUnavailable(name)),
          onTap: () => retry(slots),
        ),
    ];
  }

  /// #3611 — the row's marks, once: the long press, a right click, the
  /// ⋯ and the context-menu key open them alike. Pin and archive always
  /// (kept on this device when the source has no preference); mute and
  /// mark-unread where the server keeps the conversation's flags.
  List<RowAction> _marks(BuildContext context, InboxEntry entry) {
    final l10n = context.l10n;
    final marks = ref.read(inboxMarksProvider);
    final flags = entry.flags;
    final pinned = flags?.pinned ?? marks.pinned.contains(entry.key);
    final archived = flags?.archived ?? marks.archived.contains(entry.key);
    Future<void> apply(_Mark choice) => _applyMark(context, entry,
        choice: choice, pinned: pinned, archived: archived);
    return [
      RowAction(
        id: _Mark.pin.name,
        label: pinned ? l10n.conversationUnpin : l10n.conversationPin,
        icon: Icons.push_pin_outlined,
        // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
        onSelected: () => apply(_Mark.pin),
      ),
      if (flags != null) ...[
        RowAction(
          id: _Mark.mute.name,
          label: flags.muted
              ? l10n.conversationUnmute
              : l10n.conversationMute,
          icon: flags.muted
              ? Icons.notifications_active_outlined
              : Icons.notifications_off_outlined,
          // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
          onSelected: () => apply(_Mark.mute),
        ),
        if (entry.unread == 0)
          RowAction(
            id: _Mark.unread.name,
            label: l10n.conversationMarkUnread,
            icon: Icons.mark_chat_unread_outlined,
            // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
            onSelected: () => apply(_Mark.unread),
          ),
      ],
      RowAction(
        id: _Mark.archive.name,
        label: archived
            ? l10n.conversationUnarchive
            : l10n.conversationArchive,
        icon: Icons.archive_outlined,
        // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
        onSelected: () => apply(_Mark.archive),
      ),
    ];
  }

  /// One mark chosen from the row's menu.
  Future<void> _applyMark(
    BuildContext context,
    InboxEntry entry, {
    required _Mark choice,
    required bool pinned,
    required bool archived,
  }) async {
    final flags = entry.flags;
    if (flags != null) {
      // The server's preference: set it there, then read the inbox again.
      final actions = ref.read(messengerActionsProvider(source: entry.source));
      final id = entry.contextId;
      if (!context.mounted) return;
      await runGuarded(
        context,
        domain: 'messages',
        message: 'conversation flags failed',
        action: () => switch (choice) {
          _Mark.pin => actions.setConversationFlags(id, pinned: !pinned),
          _Mark.mute => actions.setConversationFlags(id, muted: !flags.muted),
          _Mark.archive =>
            actions.setConversationFlags(id, archived: !archived),
          _Mark.unread => actions.markConversationUnread(id),
        },
      );
      ref.invalidate(messengerInboxProvider);
      return;
    }
    if (choice == _Mark.pin) {
      ref.read(inboxMarksProvider.notifier).togglePin(entry.key);
    }
    if (choice == _Mark.archive) {
      ref.read(inboxMarksProvider.notifier).toggleArchive(entry.key);
    }
  }
}

/// #4418 -- a mark chosen from a conversation row's menu; its name is the
/// row action's id.
enum _Mark { pin, mute, unread, archive }
