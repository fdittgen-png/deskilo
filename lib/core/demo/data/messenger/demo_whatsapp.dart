// SPDX-License-Identifier: AGPL-3.0-or-later

import 'demo_messenger_book.dart';
import 'demo_messenger_domain.dart';

/// Going on in WhatsApp in the Demo, answered like the server does: the state, the shares, the line that stays and the
/// question. Nothing of it leaves the Demo.
mixin DemoWhatsapp on DemoMessengerBook {
  /// What the Demo answers for every conversation; a number nobody has. A test sets another answer.
  WhatsappHandover whatsappAnswer = const WhatsappHandover(WhatsappState.ready, number: '+33639980001');

  /// The conversations with whose other one the own number is shared, and what that person is called.
  final whatsappShared = <String, String>{};

  /// Where the thread of the conversation [contextId] is kept, or null.
  String? _threadOf(String contextId) => threads.keys.where((k) => k.endsWith('|$contextId')).firstOrNull;

  Future<WhatsappHandover?> whatsappHandover(MessageContextKind kind, String contextId, {List<String>? messages}) async {
    final shared = whatsappShared.containsKey(contextId);
    return WhatsappHandover(
      whatsappAnswer.state,
      number: whatsappAnswer.number,
      mineShared: shared,
      mineOpen: shared || whatsappAnswer.mineOpen,
      asked: whatsappAnswer.asked && !shared,
      messages: {
        for (final m in thread(kind, contextId))
          if ((messages?.contains(m.id) ?? false) && !m.noForward && !m.isNotice) m.id: m.body,
      },
    );
  }

  Future<void> shareWhatsapp(MessageContextKind kind, String contextId, {required bool on}) async {
    if (!on) return endWhatsappShare(contextId);
    final row = [...inboxRows, ...?liveInboxRows?.call()].where((r) => r['context_id'] == contextId).firstOrNull;
    whatsappShared[contextId] = '${row?['title'] ?? ''}';
  }

  Future<List<WhatsappShare>> whatsappShares() async =>
      [for (final e in whatsappShared.entries) WhatsappShare(userId: e.key, name: e.value)];

  Future<void> endWhatsappShare(String user) async => whatsappShared.remove(user);

  /// The line "went on in WhatsApp", once for each conversation of a demo.
  Future<void> noteWhatsappHandover(MessageContextKind kind, String contextId) async {
    final key = _threadOf(contextId);
    if (key == null || threads[key]!.any((m) => m.notice?.kind == NoticeKind.whatsapp)) return;
    post(key, message('', kind: kind.messageKind, notice: MessageNotice(kind: NoticeKind.whatsapp, actorName: me)));
  }

  /// The question for a number, as an ordinary message.
  Future<void> askForWhatsapp(MessageContextKind kind, String contextId, String body, {required String requestId}) async {
    final key = _threadOf(contextId);
    if (key != null) post(key, message(body, kind: kind.messageKind));
  }
}
