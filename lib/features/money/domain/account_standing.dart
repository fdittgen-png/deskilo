// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5222 -- what the member's account says across months, beside a month whose own balance may be zero: a month
// settled is not an account settled. Read from the `member_account` position (#512), in the space's one currency:
// never netted with another.
import 'member_account.dart';

/// Where the account stands across months.
enum AccountStanding {
  /// Not read (yet, or the read failed): never said to be settled.
  unknown,

  /// The member still owes money across months.
  owes,

  /// Open invoices remain, and the credit on account covers them exactly.
  coveredByCredit,

  /// The workspace owes the member (credit on account, or a refund due).
  inFavour,

  /// Nothing is open, nothing is due either way.
  settled,
}

/// The standing of [account]; null is [AccountStanding.unknown].
AccountStanding accountStandingOf(MemberAccount? account) {
  if (account == null) return AccountStanding.unknown;
  final net = account.netPositionCents;
  if (net < 0) return AccountStanding.owes;
  if (net > 0) return AccountStanding.inFavour;
  return account.openInvoices.isEmpty ? AccountStanding.settled : AccountStanding.coveredByCredit;
}
