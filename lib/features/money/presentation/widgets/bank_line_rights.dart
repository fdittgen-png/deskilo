// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which movements a person may decide about, by the right for money in and
// the right for money out.

import '../../domain/bank/bank_records.dart';

/// What the person at the list of a statement may do with its movements.
class BankLineRights {
  const BankLineRights({required this.canMatch, required this.canReconcile});

  /// The person may match money in (issueInvoices).
  final bool canMatch;

  /// The person may reconcile money out (recordOutgoingPayments).
  final bool canReconcile;

  /// Whether [line] opens for this person: to decide it, or to undo what was decided.
  bool actionable(StoredBankLine line) => switch (line.status) {
    // A supplier's refund is matched and undone by who records outgoing payments.
    _ when line.supplierMoney.refunds.isNotEmpty => canReconcile,
    _ when line.tillMoney.carries => canMatch,
    BankLineStatus.open when line.supplierMoney.credits.isNotEmpty && canReconcile => true,
    BankLineStatus.review => canMatch,
    BankLineStatus.open =>
      line.isMoneyIn ? canMatch : canReconcile,
    BankLineStatus.recorded => line.isMoneyIn && canMatch,
    BankLineStatus.reconciled => canReconcile,
    // A confirmed match of money in is undone by whoever matches.
    BankLineStatus.matched => line.isMoneyIn && canMatch,
    // A match awaiting approval opens to say where its money goes; nothing is decided here.
    BankLineStatus.pending => line.allocations.isNotEmpty && canMatch,
    // A payout's arrival or a movement set aside is reopened by the right of its direction.
    BankLineStatus.payout || BankLineStatus.setAside => line.isMoneyIn ? canMatch : canReconcile,
    _ => false,
  };

  /// Whether [line] is money in a person may match now: at the desk it is
  /// chosen on the left, its invoices shown on the right.
  bool matchable(StoredBankLine line) =>
      canMatch &&
      line.isMoneyIn &&
      line.supplierMoney.refunds.isEmpty &&
      !line.tillMoney.carries &&
      (line.status == BankLineStatus.open ||
          line.status == BankLineStatus.recorded);
}
