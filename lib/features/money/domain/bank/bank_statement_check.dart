// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a statement can be trusted before its movements are explained: its
// opening balance and its movements are its closing balance, and it begins
// where the statement before it ended. What is not known is said to be not
// known; money is called missing only between two balances the bank stated.

import 'package:meta/meta.dart';

import 'bank_records.dart';
import 'bank_statement.dart';

/// How a statement stands to the one before it of the same account and currency.
enum BankContinuity {
  /// Nothing of the account was imported before it.
  first,

  /// It opens with the balance the one before closed with.
  follows,

  /// The two balances differ: a statement between them was not imported.
  missing,

  /// Both hold the same days, so their balances cannot be compared.
  overlaps,

  /// One of the two balances is not stated by the bank.
  unknown,
}

/// The figures of one statement and what they say.
@immutable
class BankStatementCheck {
  const BankStatementCheck._({
    required this.openingCents,
    required this.openingWorkedOut,
    required this.movementsCents,
    required this.closingCents,
    required this.differenceCents,
    required this.continuity,
    required this.missingCents,
    required this.explained,
    required this.movements,
  });

  /// Checks [statement] with its [lines] against [others], the statements of
  /// the business; [statement] itself may be among them. [sameAccount] tells
  /// the other names of its account, which one bank writes in several ways.
  factory BankStatementCheck.of(
    StoredBankStatement statement,
    List<StoredBankLine> lines,
    List<StoredBankStatement> others, {
    bool Function(String account)? sameAccount,
  }) {
    final before = _before(statement, [
      for (final o in others)
        if (o.account == statement.account || (sameAccount?.call(o.account) ?? false)) o,
    ]);
    final closing = statement.closingCents;
    final sum = lines.fold(0, (sum, l) => sum + l.amountCents);
    final sameDays = before != null && before.to.isAfter(statement.from);
    // A movement that two files hold is kept with the first alone: the sum of the second is then not its own.
    final workedOut = statement.openingCents == null && closing != null && !sameDays;
    final opening = statement.openingCents ?? (workedOut ? closing - sum : null);
    final difference = opening == null || closing == null ? null : closing - opening - sum;
    final (continuity, missing) = _continuity(statement, before, opening, sameDays: sameDays, workedOut: workedOut);
    return BankStatementCheck._(
      openingCents: opening,
      openingWorkedOut: workedOut,
      movementsCents: sum,
      closingCents: closing,
      differenceCents: sameDays && difference != 0 ? null : difference,
      continuity: continuity,
      missingCents: missing,
      explained: lines.where((l) => !l.status.isOpen).length,
      movements: lines.length,
    );
  }

  /// Null when neither the bank states it nor the closing balance gives it.
  final int? openingCents;

  /// The bank did not state [openingCents]: it is the closing balance less the movements.
  final bool openingWorkedOut;
  final int movementsCents;
  final int? closingCents;

  /// What the closing balance has more than the opening balance and the
  /// movements; 0 when it adds up, null when that is not known.
  final int? differenceCents;
  final BankContinuity continuity;

  /// What lies between the two balances, for [BankContinuity.missing] alone.
  final int? missingCents;

  /// How many of the [movements] wait for nobody any more.
  final int explained;
  final int movements;

  /// The last of [others], statements of one account, that began before [statement]. A bank's notice of
  /// single payments (camt.054) has no balances and is none.
  static StoredBankStatement? _before(StoredBankStatement statement, List<StoredBankStatement> others) {
    StoredBankStatement? last;
    for (final o in others) {
      if (o.id == statement.id || o.currency != statement.currency) continue;
      if (o.format == BankFileFormat.camt054 || !o.from.isBefore(statement.from)) continue;
      if (last == null || o.to.isAfter(last.to)) last = o;
    }
    return last;
  }

  /// How [statement] stands to [before], and the money between them.
  static (BankContinuity, int?) _continuity(
    StoredBankStatement statement,
    StoredBankStatement? before,
    int? opening, {
    required bool sameDays,
    required bool workedOut,
  }) {
    if (before == null) return (BankContinuity.first, null);
    if (sameDays) return (BankContinuity.overlaps, null);
    final closed = before.closingCents;
    if (closed == null || opening == null) return (BankContinuity.unknown, null);
    if (closed == opening) return (BankContinuity.follows, null);
    // One day at the end of the first and the start of the second may hold the difference.
    if (before.to.isAtSameMomentAs(statement.from)) return (BankContinuity.overlaps, null);
    return workedOut ? (BankContinuity.unknown, null) : (BankContinuity.missing, (closed - opening).abs());
  }
}
