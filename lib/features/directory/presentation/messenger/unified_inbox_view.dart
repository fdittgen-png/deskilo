// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/messaging_windows.dart';
import '../../../../core/time/calendar_days.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/presentation/widgets/conversation_thread.dart' show showConversationThread;
import '../../../workspace/providers/workspace_directory_providers.dart';
import '../../domain/inbox_composition.dart';
import '../../domain/inbox_order.dart';
import '../../domain/messenger.dart';
import '../../providers/messenger_providers.dart';
import 'foreground_poll.dart';
import 'inbox_head.dart';
import 'inbox_list_row.dart';
import 'inbox_marks_menu.dart';
import 'inbox_message_matches.dart';
import 'inbox_said.dart';
import 'message_requests.dart';
import 'open_inbox_entry.dart';

/// #1824 -- Me › Messages: every conversation the person takes part in, on every server they connected, in one line of time.
/// It stands in the calendar's frame: the same head, the same line of businesses, their colours on every conversation.
class UnifiedInboxView extends ConsumerStatefulWidget {
  const UnifiedInboxView({super.key, this.onOpen, this.selected, this.beside});

  /// Opens a conversation in the messenger's own pane; without it one opens as a page of its own.
  final ValueChanged<InboxEntry>? onOpen;

  /// The [InboxEntry.key] of the conversation the pane shows.
  final String? selected;

  /// What stands beside the list where the window has the room for both: the open conversation.
  final Widget? beside;

  /// The room of the list beside an open conversation: names and latest words stay readable in it.
  // content-fit: the conversation list keeps names and previews readable
  static const double listWidth = 360;

  @override
  ConsumerState<UnifiedInboxView> createState() => _UnifiedInboxState();
}

class _UnifiedInboxState extends ConsumerState<UnifiedInboxView> {
  /// The list keeps its place, and its scroll, when a conversation comes to stand beside it.
  final _list = GlobalKey(debugLabel: 'inbox-list');
  InboxNarrowing _by = (view: InboxView.all, place: null, words: '');

  /// The businesses met on this visit: a chip stays while its business has nothing to show.
  final _businesses = <String, String>{};
  bool _people = false;

  /// The inbox is read again only while it is on screen and the app in the foreground; shown again, one read catches up.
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

  void _open(InboxEntry entry) {
    final open = widget.onOpen;
    if (open != null) {
      open(entry);
    } else {
      unawaited(openInboxEntry(context, ref, entry));
    }
  }

  /// #5153 -- a found message opens its conversation: the inbox's row of it when there is one, else its thread.
  void _openConversation(UnifiedInbox inbox, String conversationId) {
    final entry = inbox.entries
        .where((e) => e.kind == MessageContextKind.space && e.source.isEmpty && e.contextId == conversationId)
        .firstOrNull;
    if (entry != null) return _open(entry);
    unawaited(showConversationThread(context, ref, conversationId: conversationId));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, inbox = ref.watch(messengerInboxProvider), known = inbox.value, beside = widget.beside;
    if (known != null) {
      _businesses.addAll(inboxBusinesses(known.entries));
      _people = _people || known.entries.any((entry) => inboxPlaceOf(entry) == betweenPeople);
    }
    final list = KeyedSubtree(
      key: _list,
      child: known == null ? const SizedBox.expand() : _InboxList(state: this, inbox: known),
    );
    return MePage(
      key: const ValueKey('unified-inbox'),
      title: l10n.messagesTitle,
      search: MeSearch(
        hint: l10n.messageSearchTitle,
        fieldKey: const ValueKey('unified-inbox-search-field'),
        openKey: const ValueKey('unified-inbox-search'),
        clearKey: const ValueKey('unified-inbox-search-clear'),
        onChanged: (words) => setState(() => _by = (view: _by.view, place: _by.place, words: words)),
      ),
      tools: inboxTools(context),
      moreKey: const ValueKey('unified-inbox-more'),
      narrowing: [
        InboxNarrowingLine(
          by: _by,
          unread: known?.unread ?? 0,
          businesses: _businesses,
          tests: ref.watch(myDevelopmentWorkspaceIdsProvider),
          people: _people,
          onView: (view) => setState(() => _by = (view: view, place: _by.place, words: _by.words)),
          onPlace: (place) => setState(() => _by = (view: _by.view, place: place, words: _by.words)),
        ),
      ],
      said: inboxSaid(context, ref, inbox),
      // a second reading comes every few seconds and says nothing
      reading: known == null ? inbox.isLoading : known is ComposedInbox && known.reading,
      child: beside == null
          ? list
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: UnifiedInboxView.listWidth, child: list),
                Expanded(child: beside),
              ],
            ),
    );
  }
}

/// The conversations [state]'s narrowing leaves, under their headings.
class _InboxList extends ConsumerWidget {
  const _InboxList({required this.state, required this.inbox});

  final _UnifiedInboxState state;
  final UnifiedInbox inbox;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, by = state._by, marks = inboxMarksOf(ref), inbox = this.inbox;
    final format = ref.watch(appFormatProvider), now = format.wall(ref.watch(clockProvider).now());
    final servers = ref.watch(serverLabelsProvider).value ?? const {}, searched = by.words.trim().isNotEmpty;
    final shown = inboxShown(inbox.entries, by, marks);
    final under = inboxByHeading(shown, pinned: marks.pinned, daysAgo: (at) => calendarDaysBetween(format.wall(at), now));
    // a heading or a conversation a line, built as it scrolls in: nothing is asked for a line that is not on screen
    final lines = <Object>[
      for (final MapEntry(key: heading, value: entries) in under.entries) ...[heading, ...entries],
    ];
    final before = <Widget>[if (by.view == InboxView.all && by.place == null && !searched) const MessageRequests()];
    final after = <Widget>[
      // an inbox that is still being read is not an empty one
      if (shown.isEmpty && !searched && !(inbox is ComposedInbox && inbox.reading)) _nothing(context, l10n),
      // #5153 -- under its own matches, the older messages that hold the words
      if (searched)
        InboxMessageMatches(
          query: by.words,
          conversationsMatched: shown.isNotEmpty,
          onOpen: (id) => state._openConversation(inbox, id),
        ),
      // #2556 -- the next page of every source that has more
      if (inbox case ComposedInbox(hasMore: true, :final loadingMore))
        Center(
          child: TextButton(
            key: const ValueKey('inbox-show-older'),
            onPressed: loadingMore ? null : () => ref.read(messengerInboxProvider.notifier).more(),
            child: Text(l10n.inboxShowOlder),
          ),
        ),
    ];
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(messengerInboxProvider),
      child: ListView.builder(
        key: const ValueKey('unified-inbox-list'),
        padding: EdgeInsets.only(bottom: MeSpace.s6 + MediaQuery.paddingOf(context).bottom),
        itemCount: before.length + lines.length + after.length,
        itemBuilder: (context, index) {
          if (index < before.length) return before[index];
          index -= before.length;
          if (index >= lines.length) return after[index - lines.length];
          return switch (lines[index]) {
            final InboxHeading heading => MeHeading(
              key: ValueKey('inbox-heading-${heading.name}'),
              _headingWords(l10n, heading),
              now: heading == InboxHeading.today,
            ),
            final InboxEntry entry => InboxListRow(
              entry: entry,
              servers: servers,
              pinned: marks.pinned(entry),
              selected: entry.key == state.widget.selected,
              onOpen: () => state._open(entry),
              marks: inboxMarkActions(context, ref, entry, marks),
            ),
            _ => const SizedBox.shrink(),
          };
        },
      ),
    );
  }

  Widget _nothing(BuildContext context, AppLocalizations l10n) => MeNothing(
    key: const ValueKey('unified-inbox-empty'),
    icon: state._by.view == InboxView.unread ? Icons.done_all_rounded : Icons.forum_outlined,
    text: switch (state._by) {
      (view: InboxView.unread, place: _, words: _) => l10n.inboxNoUnread,
      (view: InboxView.archived, place: _, words: _) => l10n.inboxNoArchived,
      (view: _, place: null, words: _) => l10n.messagesEmpty,
      _ => l10n.messageSearchNothing,
    },
  );

  String _headingWords(AppLocalizations l10n, InboxHeading heading) => switch (heading) {
    InboxHeading.pinned => l10n.inboxPinned,
    InboxHeading.today => l10n.conversationToday,
    InboxHeading.yesterday => l10n.conversationYesterday,
    InboxHeading.earlier => l10n.inboxEarlier,
  };
}
