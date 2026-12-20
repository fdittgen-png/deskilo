// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 -- the bill recorded from a debit for what a contract expects: once
// saved it is sent to approval and its one line matched to the occurrences
// the person chose, by the match the contract's commitments already use
// (match_purchase_commitments_v1). The server decides again: the supplier,
// the state, what the occurrence and the line still take.
import '../../../core/ids/request_id.dart';
import '../domain/bank/bank_expected.dart';
import '../domain/lease_commitment.dart';
import '../domain/purchase.dart';
import 'commitment_commands.dart';
import 'purchase_commands.dart';

class ExpectedBillMatch {
  ExpectedBillMatch(this._purchases, this._commitments, this.expected);

  final PurchaseRepository _purchases;
  final CommitmentCommands _commitments;

  /// The occurrences chosen on the debit: one, or two summed.
  final List<ExpectedOccurrence> expected;

  // A retry after a lost answer sends the same request again: it is answered once, never made twice.
  final _submit = SameIntent();
  final _match = SameIntent();

  /// Sends the saved bill [purchaseId] to approval while it is a draft, then
  /// matches its line to [expected]. False, nothing matched, when the bill
  /// names another supplier than the contract or has other than one line:
  /// the person changed what was proposed, and matches it from the
  /// contract's commitments.
  Future<bool> call(String workspaceId, String purchaseId) async {
    if (expected.isEmpty) return false;
    var bill = await _purchases.fetchDetail(workspaceId, purchaseId);
    if (bill.summary.supplierId != expected.first.supplierId || bill.lines.length != 1) return false;
    if (bill.summary.state == PurchaseState.draft) {
      await PurchaseCommands(_purchases).submit(workspaceId, bill, _submit.idFor(purchaseId));
      bill = await _purchases.fetchDetail(workspaceId, purchaseId);
    }
    final line = bill.lines.single;
    final allocations = expectedAllocations(expected, lineNo: line.lineNo, lineGrossCents: line.grossCents);
    final intent = [purchaseId, for (final a in allocations) '${a.occurrenceId}:${a.cents}'].join(' ');
    return _commitments.match(
      workspaceId,
      CommitmentMatchCommand(
        purchaseId: purchaseId,
        revision: bill.revision,
        allocations: allocations,
        requestId: _match.idFor(intent),
      ),
    );
  }
}
