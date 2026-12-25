// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a start of a recurring cost reads and writes when the supplier has a running contract: the contracts, the period a
// bill is for, and the match of the bill to it.
import '../domain/bank/bank_expected.dart';
import '../domain/expense_repository.dart';
import '../domain/lease_commitment.dart';
import '../domain/purchase.dart';
import '../domain/recurring_cost.dart';
import 'commitment_commands.dart';
import 'expected_bill_match.dart';

/// Finds the contracts of a supplier that still run.
class RunningCosts {
  const RunningCosts(this._expenses);

  final ExpenseRepository _expenses;

  /// The contracts of [supplierId] that are not ended, read afresh.
  Future<List<RecurringCost>> runningOf(String workspaceId, String supplierId) async => [
    for (final c in recurringCosts(await _expenses.fetchExpenseSchedules(workspaceId)))
      if (c.supplierId == supplierId && c.state != RecurringCostState.ended) c,
  ];
}

/// Finds the period of a running contract a bill is for, and matches the bill to it.
class RecurringCostMatching {
  const RecurringCostMatching(this._purchases, this._commitments);

  final PurchaseRepository _purchases;
  final LeaseCommitmentRepository _commitments;

  /// The open period of [cost] nearest [day], for a bill of [supplier]; null when every period has its bill.
  Future<ExpectedOccurrence?> openPeriod(RecurringCost cost, DateTime day, {String supplier = ''}) async {
    final all = <CommitmentOccurrence>[];
    CommitmentOccurrence? near;
    DateTime? before;
    do {
      final page = await _commitments.fetchCommitments(cost.latest.workspaceId, cost.id, before: before);
      all.addAll(page.occurrences);
      before = page.nextBefore;
      near = openPeriodNear(all, day);
    } while (before != null && !_nothingNearer(near, day, before));
    if (near == null) return null;
    return ExpectedOccurrence.chosen(
      id: near.id,
      dueOn: near.dueOn,
      amountCents: near.remainingCents,
      supplierId: cost.supplierId ?? '',
      supplier: supplier,
      label: cost.title,
    );
  }

  /// The match of one saved bill to [periods]; the same one is asked again after a lost answer.
  ExpectedBillMatch matchTo(List<ExpectedOccurrence> periods) =>
      ExpectedBillMatch(_purchases, CommitmentCommands(_commitments), periods);

  /// Whether no period before [before] can lie nearer [day] than [near]: the older pages need no reading then.
  static bool _nothingNearer(CommitmentOccurrence? near, DateTime day, DateTime before) =>
      near != null && before.isBefore(day) && daysApart(before, day) >= daysApart(near.dueOn, day);
}
