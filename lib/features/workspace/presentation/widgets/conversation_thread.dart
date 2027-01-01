// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/capture/capture_shield.dart';
import '../../../../core/ids/pending_send_ids.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../directory/domain/group_details.dart';
import '../../../directory/domain/message_marks.dart';
import '../../../directory/domain/messenger.dart';
import '../../../directory/presentation/messenger/message_actions_sheet.dart';
import '../../../directory/presentation/messenger/message_marks.dart';
import '../../../directory/providers/message_marks_providers.dart';
import '../../../directory/providers/messenger_providers.dart';
import '../../domain/conversation.dart';
import '../../domain/member.dart';
import '../../domain/member_note.dart';
import '../../domain/member_note_refs.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/conversation_providers.dart';
import '../../providers/conversation_whatsapp_places.dart';
import '../../providers/workspace_providers.dart';
import 'composer_frame.dart';
import 'conversation_bubble.dart';
import 'conversation_header.dart';
import 'conversation_thread/conversation_composer_section.dart';
import 'conversation_thread/conversation_message_list.dart';
import 'conversation_thread/conversation_pages.dart';
import 'conversation_thread/conversation_thread_rules.dart';
import 'group_info_sheet.dart';
import 'message_reach_sheet.dart';

/// A conversation, by id (#687) — the thread behind a row of the
/// messaging centre, for a direct exchange or a group alike.
///
/// #821 — with `messagesHub` on the thread is a PAGE (`/conversation/:id`):
/// full height, a back gesture, a deep link. Off, the 72 % sheet stays.
Future<void> showConversationThread(
  BuildContext context,
  WidgetRef ref, {
  required String conversationId,
  String? seedBody,
}) async {
  // Read BEFORE the sheet opens, so the badge and the row weight have
  // already settled by the time it closes.
  await runGuarded(
    context,
    domain: 'workspace',
    message: 'mark conversation read failed',
    // Silent: failing to clear an unread badge must never block reading
    // the messages behind it.
    errorText: '',
    action: () =>
        ref.read(workspaceRepositoryProvider).markConversationRead(
              conversationId,
            ),
  );
  if (!context.mounted) return;
  final hub = ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.messagesHub);
  if (hub) {
    if (seedBody != null && seedBody.trim().isNotEmpty) {
      // The seed travels through the draft store, not the URL.
      ref.read(conversationDraftsProvider.notifier).set(conversationId, seedBody);
    }
    await context.push(Routes.conversation(conversationId));
    return;
  }
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => ConversationThread(
      conversationId: conversationId,
      seedBody: seedBody,
    ),
  );
}

/// The page around a thread: its [title], the conversation once it is read, and what the title opens.
typedef ConversationFrame =
    Widget Function({
      required String title,
      required Conversation? conversation,
      required VoidCallback? onOpen,
      required Widget child,
    });

class ConversationThread extends ConsumerStatefulWidget {
  const ConversationThread({
    super.key,
    required this.conversationId,
    this.seedBody,
    this.asPage = false,
    this.inPane = false,
    this.onBack,
    this.composerFrame,
    this.frame,
    this.color,
  });

  final String conversationId;

  /// #622 — pre-seeds the composer with the reference the message is
  /// about, carried over unchanged from the old sheet.
  final String? seedBody;

  /// #821 — rendered as a page (full height, back button) rather than
  /// the 72 % sheet.
  final bool asPage;

  /// In the Me messenger's pane rather than a route: Back is [onBack].
  final bool inPane;
  final VoidCallback? onBack;

  /// The messenger's draft and delivery rules around the composer (#2556).
  final ComposerFrame? composerFrame;

  /// The page that holds the thread draws its own head around it, in place of the thread's (Me's messenger).
  final ConversationFrame? frame;

  /// The colour of its business, where the page around it gives each one its own.
  final Color? color;

  @override
  ConsumerState<ConversationThread> createState() => _ConversationThreadState();
}

class _ConversationThreadState extends ConsumerState<ConversationThread> {
  /// #798 — the message the next send will quote, set by swiping a
  /// bubble right and cleared by sending or by the chip's close button.
  ({String id, String preview})? _quoted;

  /// #821 — pages of history older than the provider's newest page, loaded on demand; #5153 — joined by id.
  final _pages = ConversationPages();

  /// #5153 — one request id per draft until the server answers the send.
  final _sendIds = PendingSendIds();

  /// One key per bubble so a tapped quote can scroll to its original.
  final Map<String, GlobalKey> _bubbleKeys = {};

  /// A route's Back pops it, or leads to the messages when a link opened it; in the pane Back is the messenger's.
  VoidCallback? get _back => widget.inPane ? widget.onBack : () => PageBackButton.leave(context, home: Routes.messages);

  bool get _hub => ref
      .watch(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.messagesHub);

  /// #1824 — the workspace lets messages be forwarded, locked and
  /// traced ("What happened"); off, the bubbles offer none of it.
  bool get _forwarding => ref
      .watch(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.messageForwarding);

  MarksKey get _marksKey => (
        contextWire: 'conversation',
        contextId: widget.conversationId,
        source: ref.read(openBusinessSourceProvider),
      );

  void _messageActions(MemberNote note, {required bool mine}) {
    final marks =
        ref.read(messageMarksProvider(_marksKey)).value ?? MessageMarks.none;
    unawaited(showMessageActions(
      context,
      ref,
      MessageRef(
        kind: MessageKind.memberNote,
        messageId: note.id,
        contextKind: MessageContextKind.space,
        contextId: widget.conversationId,
        mine: mine,
        noForward: note.noForward,
        body: note.body,
        sentAt: note.createdAt,
        isNotice: note.notice != null,
        starred: marks.starred.contains(note.id),
        myReaction: marks.myReaction(note.id),
      ),
      forwarding: _forwarding,
      onInfo: mine && (ref.read(conversationsProvider).value ?? const [])
                  .any((c) => c.id == widget.conversationId && c.isGroup)
          ? () => showMessageReachSheet(
              context,
              ref,
              messageId: note.id,
              names: ref.read(memberNamesProvider).value ?? const {},
            )
          : null,
      // recorder-key-exempt: a data callback; the sheet's actions are keyed.
      onChanged: () {
        ref
          ..invalidate(conversationMessagesProvider(widget.conversationId))
          ..invalidate(messageMarksProvider(_marksKey));
      },
    ));
  }

  /// A tap on a reaction under a bubble toggles mine.
  Future<void> _react(MemberNote note, String emoji) async {
    final marks =
        ref.read(messageMarksProvider(_marksKey)).value ?? MessageMarks.none;
    await runGuarded(
      context,
      domain: 'messages',
      message: 'react to message failed',
      errorText: context.l10n.portalActionFailed,
      action: () => ref.read(messengerActionsProvider(source: _marksKey.source)).react(
            MessageKind.memberNote,
            note.id,
            marks.myReaction(note.id) == emoji ? null : emoji,
          ),
    );
    ref.invalidate(messageMarksProvider(_marksKey));
  }

  /// iOS cannot refuse a screenshot, so the conversation is told.
  Future<void> _recordCapture() async {
    try {
      await ref
          .read(messengerActionsProvider(source: _marksKey.source))
          .recordScreenCapture(
              MessageContextKind.space, widget.conversationId);
      ref.invalidate(conversationMessagesProvider(widget.conversationId));
    } on Object catch (e, st) {
      TraceLogger.instance.error('messaging', 'record screen capture failed',
          error: e, stackTrace: st);
    }
  }

  GlobalKey _keyFor(String noteId) =>
      _bubbleKeys.putIfAbsent(noteId, GlobalKey.new);

  Future<void> _loadEarlier(List<MemberNote> newest) async {
    final repository = ref.read(workspaceRepositoryProvider);
    final read = _pages.loadEarlier(
      newest,
      (before, beforeId) =>
          repository.fetchConversationMessages(widget.conversationId, before: before, beforeId: beforeId),
    );
    setState(() {});
    try {
      await read;
    } on Object catch (e, st) {
      // #5153 — said in the thread, with Try again; what is shown stays where it is.
      TraceLogger.instance.error('messaging', 'load earlier failed', error: e, stackTrace: st);
      _pages.failure = e;
    }
    if (mounted) setState(() {});
  }

  void _scrollToQuote(String noteId) {
    final ctx = _keyFor(noteId).currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.3,
      duration: const Duration(milliseconds: 300),
    );
  }

  void _markReadAsMessagesLand(String conversationId) {
    // #821 — a message that lands while the thread is OPEN is read as it
    // lands: the watermark moves again, so the badge behind never counts
    // what is on screen. #5153 — "lands" is a newest message other than
    // before (a full page keeps its length), the first one into an empty
    // thread included; what newer messages push out of the page stays shown.
    ref.listen(conversationMessagesProvider(conversationId), (prev, next) {
      final shown = next.value;
      if (shown != null) _pages.newestChanged(prev?.value, shown);
      if (ConversationPages.landed(prev?.value, shown)) {
        unawaited(ref
            .read(workspaceRepositoryProvider)
            .markConversationRead(conversationId)
            .then((_) => ref.invalidate(conversationsProvider))
            .catchError((Object e, StackTrace st) {
          TraceLogger.instance.warn('messaging', 're-mark read failed',
              error: e, stackTrace: st);
        }));
      }
    });
  }

  /// What the header does on a tap: a group opens its roster, a direct
  /// conversation opens the other member's profile.
  VoidCallback? _openFromHeader(Conversation? conversation) {
    if (conversation == null) return null;
    if (conversation.isGroup) {
      return () =>
          showGroupInfoSheet(context, ref, conversation: conversation);
    }
    final other = conversation.otherMemberId;
    if (other == null) return null;
    return () => openMemberProfile(context, ref, memberId: other);
  }

  void _marksFollow(Object? _, AsyncValue<Object?> next) {
    if (!next.isLoading) ref.invalidate(messageMarksProvider(_marksKey));
  }

  String _title(Conversation? conversation, Map<String, String> names) => conversationTitle(conversation, names,
      group: context.l10n.taxRefGroup, unknown: context.l10n.conversationUnknownMember);

  Widget _bubble(
    MemberNote note,
    Member? me,
    Map<String, String> names,
    Conversation? conversation, {
    required bool follows,
  }) {
    final hub = _hub;
    // #1824 — a forward or a screenshot is a system line of the
    // thread, never a bubble anybody could act on.
    return note.notice != null
                  ? MessageNoticeLine(
                      key: ValueKey('notice-${note.id}'),
                      notice: note.notice!,
                    )
                  : ConversationBubble(
                key: hub ? _keyFor(note.id) : null,
                note: note,
                color: widget.color,
                follows: follows,
                mine: note.fromMemberId == me?.id,
                timeOnly: hub,
                onQuoteTap: hub ? _scrollToQuote : null,
                onActions: _forwarding || hub
                    ? () => _messageActions(note, mine: note.fromMemberId == me?.id)
                    : null,
                selfIds: {?me?.id},
                mentions: mentionedNames(
                    ref.watch(conversationParticipantsProvider(widget.conversationId)).value ??
                        const <ConversationParticipant>[],
                    names),
                marks: ref.watch(messageMarksProvider(_marksKey)).value ??
                    MessageMarks.none,
                onReact: (emoji) => _react(note, emoji),
                onQuote: (quoted) => setState(() {
                  _quoted = (
                    id: quoted.id,
                    // sent with the reply, so with the stored names; the composer shows it masked
                    preview: notePreview(quoted.body, max: 80),
                  );
                }),
                // A GROUP bubble names its sender; a direct one does not.
                senderName: senderNameOf(note.fromMemberId,
                    isGroup: conversation?.isGroup ?? false, myId: me?.id, names: names),
              );
  }

  Widget _messageList(
    List<MemberNote> newest,
    Member? me,
    Map<String, String> names,
    Conversation? conversation,
  ) {
    final more = offersEarlierPage(
        hub: _hub, newest: newest.length, exhausted: _pages.exhausted, loading: _pages.loading);
    return ConversationMessageList(
      messages: _pages.shown(newest),
      hub: _hub,
      earlierRow: more || _pages.loading || _pages.failure != null
          ? EarlierPageRow(pages: _pages, onLoad: () => _loadEarlier(newest))
          : null,
      bubbleOf: (note, {required follows}) => _bubble(note, me, names, conversation, follows: follows),
    );
  }

  /// A group: its roster (for @mentions and who may post) and whether only admins post (0383); a direct
  /// conversation is always open to both.
  Widget _composerFor(
    Conversation? conversation,
    Member? me,
    Map<String, String> names,
  ) {
    final isGroup = conversation?.isGroup ?? false;
    final roster = isGroup
        ? (ref.watch(conversationParticipantsProvider(widget.conversationId)).value ??
            const <ConversationParticipant>[])
        : const <ConversationParticipant>[];
    final details = isGroup
        ? (ref.watch(conversationDetailsProvider(widget.conversationId))
                .value ??
            ConversationDetails.none)
        : ConversationDetails.none;
    return ConversationComposerSection(
      conversationId: widget.conversationId,
      frame: widget.composerFrame,
      quote: (quoted: _quoted, cancel: () => setState(() => _quoted = null)),
      view: (
        hub: _hub,
        closed: postingClosedFor(roster, isGroup: isGroup, announceOnly: details.announceOnly, myId: me?.id),
        mentions: mentionCandidates(roster, myId: me?.id, names: names),
        seedBody: widget.seedBody,
      ),
      onSend: (body) => _send(context, ref, body),
    );
  }

  @override
  Widget build(BuildContext context) {
    // A message arriving brings the reactions with it.
    ref.listen(conversationMessagesProvider(widget.conversationId), _marksFollow);
    final conversationId = widget.conversationId;
    final me = ref.watch(myMemberProvider).value;
    final names = ref.watch(memberNamesProvider).value ?? const {};
    final newest =
        ref.watch(conversationMessagesProvider(conversationId)).value ??
            const <MemberNote>[];
    _markReadAsMessagesLand(conversationId);
    final conversation = (ref.watch(conversationsProvider).value ?? const [])
        .where((c) => c.id == conversationId)
        .firstOrNull;

    final title = _title(conversation, names), onOpen = _openFromHeader(conversation), frame = widget.frame;
    final list = _messageList(newest, me, names, conversation);
    final composer = _composerFor(conversation, me, names);

    // #1824 — the thread is capture-protected while it is on screen,
    // unless the workspace switched `captureProtection` off.
    final body = CaptureShield(
      enabled: ref
          .watch(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.captureProtection),
      onScreenshot: _recordCapture,
      child: Column(children: [
        if (frame == null)
          ConversationHeader(
            title: title,
            conversation: conversation,
            asPage: widget.asPage,
            onBack: _back,
            onOpen: onOpen,
          ),
        if (conversation != null && conversation.isGroup) ref.watch(conversationWhatsappPlacesProvider).way(conversationId, title: title, newest: newest) else if (conversation != null) businessWhatsappStrip(conversationId, who: title, me: me?.id, newest: newest, write: (body) => _send(context, ref, body)), Expanded(child: list),
        if (conversation != null && !conversation.isGroup) businessWhatsappAsked(conversationId, who: title), composer,
      ]),
    );

    if (frame != null) {
      return KeyedSubtree(
        key: const ValueKey('conversation-thread'),
        child: frame(title: title, conversation: conversation, onOpen: onOpen, child: body),
      );
    }
    if (widget.asPage) {
      return SizedBox(key: const ValueKey('conversation-thread'), child: body);
    }
    // This context lives in the SHEET route, above the Scaffold, so it
    // sees the real keyboard inset — the composer lifts and the thread
    // shrinks with it rather than being buried.
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        child: SizedBox(
          key: const ValueKey('conversation-thread'),
          height: (media.size.height - media.viewInsets.bottom) * 0.72,
          child: body,
        ),
      ),
    );
  }

  Future<bool> _send(BuildContext context, WidgetRef ref, String body) async {
    final conversationId = widget.conversationId;
    final l10n = context.l10n;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'send conversation message failed',
      requestId: _sendIds.idFor(conversationId, body),
      errorText: l10n.workspaceGenericError,
      // #5153 — a send repeated after a lost answer carries the same id: one message.
      action: () => ref
          .read(workspaceRepositoryProvider)
          .sendConversationMessage(conversationId, body, requestId: _sendIds.idFor(conversationId, body)),
    );
    if (ok) _sendIds.settled(conversationId);
    if (!ok || !mounted) return ok; // a late answer: nothing to refresh
    setState(() => _quoted = null);
    ref.read(conversationDraftsProvider.notifier).set(conversationId, '');
    // The thread shows it land, so no snack — but the LIST behind still
    // holds the old preview and order.
    ref
      ..invalidate(conversationMessagesProvider(conversationId))
      ..invalidate(conversationsProvider);
    return true;
  }
}
