// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the events a message's history records, as named values.

/// #4418 -- what happened to a message, decoded once from its event's
/// name; an event a newer server records is [unknown] and still shown.
enum MessageEventKind {
  sent('sent'),
  read('read'),
  forwarded('forwarded'),

  /// On a copy: where the original was written.
  forwardedFrom('forwarded_from'),
  deleted('deleted'),
  captured('captured'),

  /// The message asked for a WhatsApp number.
  whatsappAsked('whatsapp_asked'),

  /// An event this app does not word.
  unknown('');

  const MessageEventKind(this.wire);

  /// The event as the server records it.
  final String wire;

  /// [raw] as this app reads it; an event it does not know is [unknown].
  static MessageEventKind fromWire(String? raw) {
    for (final k in values) {
      if (k != unknown && k.wire == raw) return k;
    }
    return unknown;
  }
}
