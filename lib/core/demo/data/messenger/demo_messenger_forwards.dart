// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1824 -- the server's rules of a forward, kept because the widget tests read their outcome here: a forward copies the
// message into the target with its origin, leaves a notice in the source and a `forwarded` event on it; a locked
// message refuses; a screen capture leaves a notice. #4718: its own unit.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'demo_messenger_book.dart';
import 'demo_messenger_domain.dart';
import 'demo_messenger_rules.dart';

class DemoMessengerForwards {
  DemoMessengerForwards(this._b);

  final DemoMessengerBook _b;

  String forward(
    MessageKind kind,
    String messageId,
    MessageContextKind targetKind,
    String targetId,
  ) {
    _b.guard();
    final refusal = _b.refuseForward;
    if (refusal != null) throw PostgrestException(message: refusal);
    if (targetKind == MessageContextKind.space) _b.requireSpaceMessages?.call();
    final target = demoInboxTitle(_b.inboxRows, targetId) ?? targetId;
    _b.forwards.add((messageId: messageId, target: targetId));
    (_b.events[messageId] ??= []).add(
      MessageEvent(
        event: 'forwarded',
        at: _b.now,
        actorName: _b.me,
        detail: {'target_label': target},
      ),
    );
    final at = _b.find(messageId);
    // A space message lives in the workspace fake; the forward is still recorded, the copy and the notice are that
    // server's business.
    if (at == null) return 'forward-${_b.forwards.length}';
    final source = _b.threads[at.key]![at.index];
    if (source.noForward) {
      _b.forwards.removeLast();
      _b.events[messageId]!.removeLast();
      throw StateError('message is locked');
    }
    final copy = _b.message(
      source.body,
      kind: targetKind.messageKind,
      origin: ForwardOrigin(
        kind: kind,
        messageId: messageId,
        contextLabel: at.key,
        authorName: source.authorName,
        sentAt: source.createdAt,
      ),
    );
    _b.post(demoThreadKey(targetKind, targetId), copy);
    final notice = MessageNotice(
      kind: NoticeKind.forwarded,
      actorName: _b.me,
      targetLabel: target,
    );
    _b.post(at.key, _b.message('', kind: kind, notice: notice));
    return copy.id;
  }

  void setLock(String messageId, {required bool locked}) {
    _b.guard();
    final at = _b.find(messageId);
    if (at == null) return;
    final thread = _b.threads[at.key]!;
    thread[at.index] = demoWithForwardLock(thread[at.index], locked: locked);
  }

  List<MessageEvent> history(String messageId) {
    _b.guard();
    return _b.events[messageId] ?? const [];
  }

  /// The line "went on in WhatsApp", once for each conversation of a demo.
  void noteWhatsapp(MessageContextKind kind, String contextId) {
    final key = _b.threads.keys.where((k) => k.endsWith('|$contextId')).firstOrNull;
    if (key == null || _b.threads[key]!.any((m) => m.notice?.kind == NoticeKind.whatsapp)) return;
    final notice = MessageNotice(kind: NoticeKind.whatsapp, actorName: _b.me);
    _b.post(key, _b.message('', kind: kind.messageKind, notice: notice));
  }

  /// The question for a number, as an ordinary message.
  void askWhatsapp(MessageContextKind kind, String contextId, String body) {
    final key = _b.threads.keys.where((k) => k.endsWith('|$contextId')).firstOrNull;
    if (key != null) _b.post(key, _b.message(body, kind: kind.messageKind));
  }

  void recordCapture(MessageContextKind kind, String contextId) {
    _b.captures.add(contextId);
    final key = _b.threads.keys
        .where((k) => k.endsWith('|$contextId'))
        .firstOrNull;
    if (key == null) return;
    _b.post(
      key,
      _b.message(
        '',
        kind: kind.messageKind,
        notice: MessageNotice(kind: NoticeKind.captured, actorName: _b.me),
      ),
    );
  }
}
