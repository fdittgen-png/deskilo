// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the messenger's refusals and the requests and blocks between two people (#1824), apart from the
// conversations they lead to (messenger.dart re-exports this file).
import 'messenger_wire.dart';

/// A refusal the server states in words a person can act on (0316),
/// told apart from a fault so the thread can say WHY instead of "try
/// again". Unknown messages stay faults.
enum MessengerRefusal {
  locked,
  forwardingOff,
  tooLong,
  closed,
  unavailable,
  limit,
  requestPending;

  static MessengerRefusal? of(String? serverMessage) =>
      switch (serverMessage?.trim()) {
        'the author locked this message' ||
        'a notice cannot be forwarded' => locked,
        'forwarding is off in this space' => forwardingOff,
        'message too long for this conversation' => tooLong,
        'inquiry closed' => closed,
        'inquiries unavailable' ||
        'workspace not published' ||
        'inquiry unavailable' => unavailable,
        'message limit reached' => limit,
        'request pending' => requestPending,
        _ => null,
      };
}

/// A first message from someone outside my reachability, held until I answer
/// (0388): accept, ignore or block.
class MessageRequest {
  const MessageRequest({
    required this.conversationId,
    required this.userId,
    this.name = '',
    this.body = '',
  });
  final String conversationId;
  final String userId;
  final String name;
  final String body;

  static MessageRequest? fromRow(Map<String, dynamic> row) {
    final id = row['conversation_id'];
    final user = row['user_id'];
    if (id is! String || user is! String) return null;
    return MessageRequest(
      conversationId: id,
      userId: user,
      name: wireText(row['name']),
      body: wireText(row['body']),
    );
  }
}

/// An account I blocked (0387): neither of us sees or reaches the other.
class BlockedAccount {
  const BlockedAccount({required this.userId, this.name = ''});
  final String userId;
  final String name;

  static BlockedAccount? fromRow(Map<String, dynamic> row) {
    final id = row['user_id'];
    if (id is! String) return null;
    return BlockedAccount(userId: id, name: wireText(row['name']));
  }
}
