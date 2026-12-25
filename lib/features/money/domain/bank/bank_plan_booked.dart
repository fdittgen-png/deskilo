// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a movement, read again, holds a plan that was sent and whose answer did not come.
import 'bank_records.dart';
import 'bank_split_plan.dart';

/// Finds a plan on a movement that was read again.
extension BankPlanBooked on BankSplitPlan {
  /// Where [now] stands when it pays every invoice of this plan beside what the movement paid [before]; a part that
  /// waits for its approval counts, for it was sent. Null when it does not.
  BankLineStatus? bookedOn(StoredBankLine now, {required StoredBankLine before}) {
    // An older server lists no parts: there the movement names the one invoice it was matched with.
    if (now.allocations.isEmpty) {
      final matched = now.status == BankLineStatus.matched || now.status == BankLineStatus.pending;
      return matched && parts.length == 1 && now.invoiceId == parts.single.invoiceId ? now.status : null;
    }
    int paid(StoredBankLine line, String id) =>
        line.allocations.where((a) => a.invoiceId == id).fold(0, (sum, a) => sum + a.amountCents);
    if (!parts.every((p) => paid(now, p.invoiceId) >= paid(before, p.invoiceId) + p.appliedCents)) return null;
    final waits = now.allocations.any((a) => a.pending && parts.any((p) => p.invoiceId == a.invoiceId));
    return waits ? BankLineStatus.pending : now.status;
  }
}
