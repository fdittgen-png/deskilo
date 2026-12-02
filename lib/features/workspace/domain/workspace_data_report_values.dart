// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the named values a data report's rows carry, decoded once for the
// report's words: a purchase document's kind or state, and a member's role.

/// A purchase document's kind or state as the report row states it.
enum DataReportPurchaseWord {
  bill('bill'),
  creditNote('credit_note'),
  memberReceipt('member_receipt'),
  draft('draft'),
  pending('pending'),
  approved('approved'),
  rejected('rejected'),
  cancelled('cancelled'),
  archived('archived'),

  /// Another value: worded by the workbook's own value names.
  other('');

  const DataReportPurchaseWord(this.wire);

  /// The value as the row states it.
  final String wire;

  /// [raw] as this app reads it; anything else is [other].
  static DataReportPurchaseWord fromWire(String? raw) {
    for (final w in values) {
      if (w != other && w.wire == raw) return w;
    }
    return other;
  }
}

/// A member's role as the report row states it; anything else reads as a member.
enum DataReportRole {
  owner('owner'),
  admin('admin'),
  kiosk('kiosk'),
  member('member');

  const DataReportRole(this.wire);

  /// The role as the row states it.
  final String wire;

  /// [raw] as this app reads it; anything else is [member].
  static DataReportRole fromWire(String? raw) {
    for (final r in values) {
      if (r.wire == raw) return r;
    }
    return member;
  }
}
