// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/capture/capture_shield.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/messaging_windows.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/board/board_tools.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../domain/conversation_delivery.dart';
import '../../domain/conversation_target.dart';
import '../../domain/message_marks.dart';
import '../../domain/messenger.dart';
import '../../providers/conversation_pane_providers.dart';
import '../../providers/message_marks_providers.dart';
import '../../providers/messenger_providers.dart';
import 'account_group_reach_sheet.dart';
import 'account_group_sheet.dart';
import 'block_person.dart';
import 'context_thread/context_thread_composer.dart';
import 'context_thread/context_thread_list.dart';
import 'context_thread/context_thread_rules.dart';
import 'context_thread_parts.dart';
import 'conversation_face.dart';
import 'environment_pill.dart';
import 'foreground_poll.dart';
import 'message_actions_sheet.dart';
import 'refusal_text.dart';

/// #1824 — one conversation of the unified inbox that is not a space
/// thread of the space I am in: an account conversation, an inquiry, or
/// a space conversation on another server or in another space.
///
/// One screen for all of them, so the receipts, the origin line of a
/// forward, the system lines and the actions look and behave the same.
/// It is always capture-protected: an account conversation belongs to
/// two people and no workspace can switch that off, and an inquiry's
/// requester is outside any space whose flag could.
class ContextThreadScreen extends ConsumerStatefulWidget {
  const ContextThreadScreen({
    super.key,
    required this.kind,
    required this.contextId,
    required this.title,
    this.subtitle = '',
    this.source = '',
    this.workspaceId,
    this.business,
    this.peer,
    this.onBack,
    this.onClose,
    this.banner,
  });

  final MessageContextKind kind;

  /// '' for an account conversation that does not exist yet: the first
  /// message opens it.
  final String contextId;
  final String title;
  final String subtitle;
  final String source;

  /// The business the conversation belongs to, on this server; its test side is marked in the title.
  final String? workspaceId;

  /// The business the conversation is about, on whichever server: its messages wear its colour.
  final String? business;

  /// The other person of an account conversation — who a reply goes to.
  final String? peer;

  /// Shown as the header's Back when the thread is the focused page of the
  /// messenger rather than a route of its own.
  final VoidCallback? onBack;

  /// Leaves the thread when it ends (blocked, group left) and is not a
  /// route to pop: the messenger's pane closes it instead.
  final VoidCallback? onClose;

  /// A line under the header from the page that holds the thread (Me: the businesses we share); none by default.
  final Widget? banner;

  @override
  ConsumerState<ContextThreadScreen> createState() => _ContextThreadState();
}

class _ContextThreadState extends ConsumerState<ContextThreadScreen> {
  final _body = TextEditingController();
  late String _contextId = widget.contextId;
  final List<ContextMessage> _earlier = [];
  bool _busy = false;
  bool _loadingEarlier = false;
  late final ForegroundPoll _poll;

  /// The composer's seed and its generation: a send that settles after the
  /// thread opened gives the composer the draft as it is then.
  late String _seed = _draft.restored;
  int _seedGen = 0;

  bool get _isInquiry => widget.kind.isInquiry;
  bool get _isGroup => widget.kind == MessageContextKind.accountGroup;

  late final _draft = ThreadDraft(
    ref.read(authStateProvider).value,
    ref,
    () => conversationDraftKey(source: widget.source, kind: widget.kind,
        contextId: _contextId, peer: widget.peer),
  );

  @override
  void initState() {
    super.initState();
    _body
      ..text = _draft.restored
      ..addListener(() => _draft.keep(_body.text));
    // Polls and marks read only while shown, in the foreground.
    _poll = ForegroundPoll(
      period: ref.read(messagingWindowsProvider).threadPoll,
      onTick: _tick,
      onResume: () {
        _tick();
        unawaited(_markRead());
      },
    );
    unawaited(Future.microtask(_markRead));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A hidden tab turns tickers off, not timers: the poll is told.
    _poll.setShown(shown: TickerMode.valuesOf(context).enabled);
  }

  void _tick() {
    if (mounted && _contextId.isNotEmpty && _earlier.isEmpty) {
      ref
        ..invalidate(_provider)
        ..invalidate(messageMarksProvider(_marksKey));
    }
  }

  @override
  void dispose() {
    _poll.dispose();
    _body.dispose();
    super.dispose();
  }

  ContextMessagesProvider get _provider =>
      contextMessagesProvider(widget.kind, _contextId, source: widget.source);

  Future<void> _markRead() async {
    // Only a thread the person actually sees is read.
    if (_contextId.isEmpty || !mounted || !_poll.active) return;
    try {
      await ref
          .read(messengerActionsProvider(source: widget.source))
          .markRead(widget.kind, _contextId);
      if (mounted) ref.invalidate(messengerInboxProvider);
    } on Object catch (e, st) {
      // A receipt that does not move must never block reading.
      TraceLogger.instance.warn(
        'messages',
        'mark conversation read failed',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> _send() async {
    final text = _body.text.trim();
    // One send at a time per conversation, also across a reopened thread;
    // an unconfirmed one is read again first, never resent blindly.
    if (_busy || text.isEmpty) return;
    if (ref.read(conversationSendsProvider)[_draft.key] != null) return;
    setState(() => _busy = true);
    String? landed;
    final ok = await _draft.deliver(text, runMessenger(
      context,
      message: 'send message failed',
      errorText: context.l10n.applicationReplyFailed,
      action: () async {
        landed = await ref
            .read(messengerActionsProvider(source: widget.source))
            .send(
              kind: widget.kind,
              contextId: _contextId,
              body: text,
              peer: widget.peer,
            );
      },
    )) ?? false;
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        if (_body.text.trim() == text) _body.clear(); // typed since: kept
        _earlier.clear();
        _contextId = landed ?? _contextId;
      }
    });
    if (ok) {
      ref
        ..invalidate(_provider)
        ..invalidate(messengerInboxProvider);
    }
  }

  /// A send settled: the composer shows the draft as it is now — the text
  /// back after a refusal, nothing after a late delivery.
  void _settled() {
    final draft = _draft.current;
    if (!mounted || _busy || draft == _body.text) return;
    setState(() {
      _body.text = _seed = draft;
      _seedGen++;
    });
  }

  /// The note on a send that waits — none for the one this thread is
  /// sending right now. A send that settles (here or in this thread opened
  /// earlier) and a delivery that clears the draft late reach the composer.
  Widget? _deliveryNote() {
    final key = _draft.key;
    ref
      ..listen(conversationSendsProvider.select((s) => s[key]),
          (before, now) => before != null && now == null ? _settled() : null)
      ..listen(conversationDraftsProvider.select((d) => d[key]),
          (_, _) => _settled());
    final phase = ref.watch(conversationSendsProvider.select((s) => s[key]));
    if (phase == null || (_busy && phase == SendPhase.inFlight)) return null;
    return DeliveryNote(phase, onReview: _review);
  }

  /// Read again after an unconfirmed send: the person sees whether it
  /// arrived and decides.
  void _review() {
    _draft.reviewed();
    _earlier.clear(); // read again from the newest page, which rebuilds
    ref
      ..invalidate(_provider)
      ..invalidate(messengerInboxProvider);
  }

  Future<void> _loadEarlier(ContextMessage oldest) async {
    if (_loadingEarlier) return;
    setState(() => _loadingEarlier = true);
    try {
      final page = await ref
          .read(messengerActionsProvider(source: widget.source))
          .messages(widget.kind, _contextId, before: oldest);
      if (mounted) setState(() => _earlier.addAll(page));
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'messages',
        'load earlier messages failed',
        error: e,
        stackTrace: st,
      );
    } finally {
      if (mounted) setState(() => _loadingEarlier = false);
    }
  }

  Future<void> _recordCapture() async {
    if (_contextId.isEmpty || _isGroup) return;
    final actions = ref.read(messengerActionsProvider(source: widget.source));
    if (await recordThreadCapture(actions, widget.kind, _contextId) && mounted) {
      ref.invalidate(_provider);
    }
  }

  Future<void> _block() async {
    final peer = widget.peer;
    if (peer == null) return;
    final done = await confirmAndBlock(context, ref,
        source: widget.source, peer: peer, name: widget.title);
    if (done && mounted) _leave();
  }

  /// Who is in the group; a group the person left has no thread.
  Future<void> _openGroup() async {
    final left = await showAccountGroupSheet(context, _contextId);
    if (left == true && mounted) _leave();
  }

  /// The thread ended: its pane closes, or its route pops.
  void _leave() {
    final close = widget.onClose;
    if (close != null) {
      close();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete(ContextMessage message) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (_) => const MessageDeleteDialog(),
    );
    if (confirmed != true || !mounted) return;
    final ok = await runGuarded(
      context,
      domain: 'messages',
      message: 'delete account message failed',
      errorText: l10n.portalActionFailed,
      action: () => _isGroup
          ? ref
              .read(messengerActionsProvider(source: widget.source))
              .deleteGroupMessage(message.id)
          : ref
              .read(messengerActionsProvider(source: widget.source))
              .deleteAccountMessage(message),
    );
    if (!ok || !mounted) return;
    setState(_earlier.clear);
    ref.invalidate(_provider);
    AppSnack.success(
      context,
      l10n.messengerDeleted,
      replace: true,
    );
  }

  Future<void> _close() async {
    final l10n = context.l10n;
    final ok = await runGuarded(
      context,
      domain: 'messages',
      message: 'close inquiry failed',
      errorText: l10n.portalActionFailed,
      action: () => ref
          .read(messengerActionsProvider(source: widget.source))
          .closeInquiry(_contextId),
    );
    if (!ok || !mounted) return;
    ref.invalidate(messengerInboxProvider);
    AppSnack.success(
      context,
      l10n.messengerInquiryClosed,
      replace: true,
    );
  }

  MarksKey get _marksKey => (
        contextWire: widget.kind.targetWire,
        contextId: _contextId,
        source: widget.source,
      );

  void _actions(ContextMessage message) {
    final marks =
        ref.read(messageMarksProvider(_marksKey)).value ?? MessageMarks.none;
    unawaited(showMessageActions(
      context,
      ref,
      MessageRef(
        kind: message.kind,
        messageId: message.id,
        contextKind: widget.kind,
        contextId: _contextId,
        mine: message.mine,
        noForward: message.noForward,
        source: widget.source,
        body: message.body,
        sentAt: message.createdAt,
        isNotice: message.isNotice,
        starred: marks.starred.contains(message.id),
        myReaction: marks.myReaction(message.id),
      ),
      onDelete: deletableByMe(message) ? () => _delete(message) : null,
      onInfo: message.mine && _isGroup
          ? () => showGroupReachSheet(context, ref, messageId: message.id)
          : null,
      // recorder-key-exempt: a data callback; the sheet's actions are keyed.
      onChanged: () {
        ref
          ..invalidate(_provider)
          ..invalidate(messageMarksProvider(_marksKey));
      },
    ));
  }

  Future<void> _react(ContextMessage message, String emoji) async {
    final marks =
        ref.read(messageMarksProvider(_marksKey)).value ?? MessageMarks.none;
    await runMessenger(
      context,
      message: 'react to message failed',
      errorText: context.l10n.portalActionFailed,
      action: () => ref
          .read(messengerActionsProvider(source: widget.source))
          .react(
            message.kind,
            message.id,
            marks.myReaction(message.id) == emoji ? null : emoji,
          ),
    );
    ref.invalidate(messageMarksProvider(_marksKey));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final messages = _contextId.isEmpty
        ? const AsyncData<List<ContextMessage>>([])
        : ref.watch(_provider);
    if (_contextId.isNotEmpty) {
      // A message that lands while the thread is open is read as it
      // lands, so the other side's receipt and my badge stay true.
      ref.listen(_provider, (previous, next) {
        final before = previous?.value?.length ?? 0;
        final after = next.value?.length ?? 0;
        if (messagesLanded(before: before, after: after)) unawaited(_markRead());
      });
    }
    final note = _deliveryNote(), onBack = widget.onBack;
    final openGroup = _isGroup && _contextId.isNotEmpty ? () => unawaited(_openGroup()) : null;
    return MePage(
      key: const ValueKey('context-thread'),
      title: widget.title,
      about: widget.subtitle.isEmpty ? null : ConversationPlace(widget.subtitle, workspaceId: widget.workspaceId),
      face: ConversationFace(kind: widget.kind, title: widget.title, business: widget.business),
      onTitle: openGroup,
      titleKey: const ValueKey('agroup-title'),
      back: onBack == null ? null : ThreadBack(onBack),
      inPanel: onBack == null && widget.onClose != null,
      moreKey: const ValueKey('context-thread-more'),
      tools: [
        if (_isInquiry && _contextId.isNotEmpty)
          BoardTool.keyed(
            key: const ValueKey('inquiry-close'),
            icon: Icons.task_alt,
            label: l10n.messengerInquiryClose,
            onPressed: _close,
            place: BoardToolPlace.beside,
          ),
        if (openGroup != null)
          BoardTool.keyed(
            key: const ValueKey('agroup-info'),
            icon: Icons.groups_outlined,
            label: l10n.taxRefGroup,
            onPressed: openGroup,
          ),
        if (widget.kind == MessageContextKind.account && widget.peer != null)
          BoardTool.keyed(
            key: const ValueKey('account-block'),
            icon: Icons.block_outlined,
            label: l10n.blockPersonAction,
            onPressed: _block,
          ),
      ],
      said: [?widget.banner],
      child: CaptureShield(
        onScreenshot: _recordCapture,
        child: Column(
          children: [
            Expanded(
              child: switch (messages) {
                AsyncData(value: final newest) => _list([...newest, ..._earlier],
                    full: newest.length >= MessengerRules.pageSize),
                AsyncError(:final error) => ReadFailureBanner(
                  error: error,
                  retryKey: const ValueKey('context-thread-retry'),
                  onRetry: () => ref.invalidate(_provider),
                ),
                _ => const LoadingView(),
              },
            ),
            if (_draft.restored.isNotEmpty) const DraftSessionNote(),
            ?note,
            _composer(),
          ],
        ),
      ),
    );
  }

  Widget _list(List<ContextMessage> rows, {required bool full}) => ContextThreadList(
        rows: rows,
        view: (
          more: offersEarlierMessages(widget.kind, fullPage: full),
          loadingEarlier: _loadingEarlier,
          marks: ref.watch(messageMarksProvider(_marksKey)).value ?? MessageMarks.none,
          selfId: ref.watch(myAccountIdProvider),
          color: conversationHue(context, widget.business),
          // with one person, the head says who
          named: widget.kind != MessageContextKind.account,
        ),
        actions: (loadEarlier: _loadEarlier, open: _actions, react: _react),
      );

  /// A remote server's thread keeps the plain field; a local one, the composer with references.
  Widget _composer() => widget.source.isNotEmpty
      ? PlainComposer(controller: _body, busy: _busy, onSend: _send)
      : ContextThreadComposer(
          thread: (kind: widget.kind, contextId: _contextId, peer: widget.peer),
          selfId: ref.watch(myAccountIdProvider),
          body: _body,
          seed: (text: _seed, gen: _seedGen),
          onSend: _send,
        );
}
