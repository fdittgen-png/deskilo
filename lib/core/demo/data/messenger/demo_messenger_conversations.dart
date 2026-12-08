// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a conversation's details and the marks on its messages: the description and announce-only switch, its
// admins, a message's reach, reactions, stars and edits, and the workspaces shared with a person (0381).
import 'demo_messenger_book.dart';
import 'demo_messenger_domain.dart';

class DemoMessengerConversations {
  DemoMessengerConversations(this._b);

  final DemoMessengerBook _b;

  ConversationDetails details(String id) {
    _b.guard();
    return _b.details[id] ?? ConversationDetails.none;
  }

  void setDetails(
    String id, {
    required String description,
    required bool announceOnly,
  }) {
    _b.guard();
    _b.details[id] = ConversationDetails(
      description: description,
      announceOnly: announceOnly,
    );
  }

  void setAdmin(String id, String memberId, {required bool admin}) {
    _b.guard();
    _b.adminChanges.add((conversation: id, member: memberId, admin: admin));
  }

  MessageReach reach(String messageId) {
    _b.guard();
    return _b.reach ?? MessageReach(sentAt: _b.now);
  }

  MessageMarks marks(String contextWire, String contextId) {
    _b.guard();
    return _b.marksByContext['$contextWire|$contextId'] ?? MessageMarks.none;
  }

  void react(MessageKind kind, String messageId, String? emoji) {
    _b.guard();
    _b.reactions.add((kind: kind, id: messageId, emoji: emoji));
  }

  bool toggleStar(String messageId) {
    _b.guard();
    return _b.starredIds.add(messageId) || !_b.starredIds.remove(messageId);
  }

  void edit(MessageKind kind, String messageId, String body) {
    _b.guard();
    _b.edits.add((kind: kind, id: messageId, body: body));
  }

  List<StarredMessage> starred() {
    _b.guard();
    return const [];
  }

  List<({String id, String name})> sharedWorkspaces(String user) {
    _b.guard();
    return _b.shared[user] ?? const [];
  }
}
