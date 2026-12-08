// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the person-to-person conversations and a space's member notes: their messages, a send, a delete.
import 'demo_messenger_book.dart';
import 'demo_messenger_domain.dart';
import 'demo_messenger_rules.dart';

class DemoMessengerDirect {
  DemoMessengerDirect(this._b);

  final DemoMessengerBook _b;

  List<ContextMessage> accountMessages(String conversation) {
    _b.guard();
    return _b.thread(MessageContextKind.account, conversation);
  }

  /// A message to [recipient], in the conversation the inbox keeps with them: its id.
  String sendAccount(String recipient, String body) {
    _b.guard();
    final conversation = demoConversationWith(_b.inboxRows, recipient);
    _b.post(
      demoThreadKey(MessageContextKind.account, conversation),
      _b.message(body, kind: MessageKind.accountMessage),
    );
    return conversation;
  }

  void deleteAccount(String message) {
    _b.guard();
    _b.deleted.add(message);
    final at = _b.find(message);
    if (at != null) _b.threads[at.key]!.removeAt(at.index);
  }

  List<ContextMessage> spaceMessages(String conversation) {
    _b.guard();
    return _b.thread(MessageContextKind.space, conversation);
  }

  void sendSpace(String conversation, String body) {
    _b.guard();
    _b.post(
      demoThreadKey(MessageContextKind.space, conversation),
      _b.message(body, kind: MessageKind.memberNote),
    );
  }
}
