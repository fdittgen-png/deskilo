// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the messenger's words for what a conversation is and how the server refuses (#1824), on the wire they are
// spoken in; messenger.dart re-exports them.

/// The context a conversation belongs to, on the wire `my_inbox` speaks.
enum MessageContextKind {
  /// A conversation inside a space (direct or group).
  space('space'),

  /// Person to person, across servers.
  account('account'),

  /// A group of people (0384): members of one workspace, several or none.
  accountGroup('account_group'),

  /// An inquiry I wrote to a space.
  inquiryOut('inquiry_out'),

  /// An inquiry a person wrote to a space I host.
  inquiryIn('inquiry_in');

  const MessageContextKind(this.wire);
  final String wire;

  static MessageContextKind? fromWire(Object? value) =>
      values.where((k) => k.wire == value).firstOrNull;

  /// The message table behind the context — what `forward_message`,
  /// `message_history` and the lock name as `p_kind`.
  MessageKind get messageKind => switch (this) {
    space => MessageKind.memberNote,
    account => MessageKind.accountMessage,
    accountGroup => MessageKind.groupMessage,
    inquiryOut || inquiryIn => MessageKind.inquiryMessage,
  };

  /// What `forward_message` calls a conversation of this context.
  String get targetWire => switch (this) {
    space => 'conversation',
    account => 'account_conversation',
    accountGroup => 'account_group',
    inquiryOut || inquiryIn => 'inquiry',
  };

  bool get isInquiry => this == inquiryOut || this == inquiryIn;
}

/// The three message tables, as the server names them.
enum MessageKind {
  memberNote('member_note'),
  accountMessage('account_message'),
  inquiryMessage('inquiry_message'),
  groupMessage('group_message');

  const MessageKind(this.wire);
  final String wire;

  static MessageKind? fromWire(Object? value) =>
      values.where((k) => k.wire == value).firstOrNull;
}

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
  requestPending,

  /// The two asked each other for a number in the last seven days.
  whatsappAsked,

  /// There is no own WhatsApp number to share.
  whatsappNumberMissing;

  static MessengerRefusal? of(String? serverMessage) =>
      switch (serverMessage?.trim()) {
        'whatsapp already asked' => whatsappAsked,
        'whatsapp number missing' => whatsappNumberMissing,
        'whatsapp question not needed' || 'whatsapp unavailable' => unavailable,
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
