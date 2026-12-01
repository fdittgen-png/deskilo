// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a payment match stands, decoded once from the
// `invoice_matches.status` text (0067: pending, confirmed).

/// Whether a payment match stands or still waits for its validators.
enum MatchStatus {
  /// A validation quorum still decides; the invoice is not settled by it yet.
  pending('pending'),

  /// The match stands.
  confirmed('confirmed'),

  /// A status a newer server sent and this app does not know: it is never
  /// read as waiting, and never as the confirmation that closes an invoice.
  unknown('');

  const MatchStatus(this.wire);

  /// The name the server stores.
  final String wire;

  /// [raw] as this app reads it; a value it does not know is [unknown].
  static MatchStatus fromWire(String? raw) {
    for (final s in values) {
      if (s != unknown && s.wire == raw) return s;
    }
    return unknown;
  }
}
