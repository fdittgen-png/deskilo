// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- what settles an obligation, as the server settles it: a reimbursement, an offset against an invoice, a
// supplier's credit note applied to its bill, a reversal; each guarded by its revision, never beyond what remains,
// and replayed under its request id.
import '../../../codes/dk_code.dart';
import '../../../time/workspace_time.dart';
import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchase_tax.dart';
import 'demo_purchases_domain.dart';

class DemoPurchaseSettlements {
  DemoPurchaseSettlements(this._b);

  final DemoPurchaseBook _b;

  /// The payable of [obligationId] at [revision], refused when [cents] is not a part of what remains.
  (int, PurchaseObligation) _payable(
    String obligationId,
    int revision,
    int cents,
  ) {
    final i = _b.row(obligationId);
    if (i < 0) throw StateError('unknown obligation');
    final o = _b.payables[i].obligation;
    if (o.revision != revision) throw StateError('stale revision');
    if (o.state == ObligationState.held) {
      throw demoRefused(DkCode.dkx10, 'this payable is held until a person who approves expenses releases it');
    }
    if (!o.payable || cents <= 0 || cents > o.remainingCents) {
      throw StateError('the amount exceeds what remains of the claim');
    }
    return (i, o);
  }

  /// Settles payable [i] by [allocation] under [requestId].
  PurchaseObligation _settle(
    int i,
    PurchaseObligation o,
    SettlementAllocation allocation,
    String requestId,
  ) {
    final next = demoRestate(
      o,
      paid: o.paidCents + allocation.amountCents,
      allocations: [...o.allocations, allocation],
    );
    _b.store(i, next);
    return _b.settled[requestId] = next;
  }

  PurchaseObligation reimburse(ReimbursementCommand command) {
    if (_b.settled[command.requestId] case final replay?) return replay;
    final (i, o) = _payable(
      command.obligationId,
      command.revision,
      command.amountCents,
    );
    return _settle(
      i,
      o,
      SettlementAllocation(
        id: 'demo-allocation-${o.allocations.length + 1}',
        isReversal: false,
        amountCents: command.amountCents,
        method: command.method.wire,
        reference: command.reference,
        paidOn: command.paidOn,
      ),
      command.requestId,
    );
  }

  PurchaseObligation offset(ClaimOffset offset) {
    if (_b.settled[offset.requestId] case final replay?) return replay;
    final (i, o) = _payable(
      offset.obligationId,
      offset.revision,
      offset.amountCents,
    );
    final next = _settle(
      i,
      o,
      SettlementAllocation(
        id: 'demo-offset-${o.allocations.length + 1}',
        isReversal: false,
        isOffset: true,
        amountCents: offset.amountCents,
        method: 'offset',
        reference: offset.invoiceId,
      ),
      offset.requestId,
    );
    _b.onOffset?.call(offset.invoiceId, offset.amountCents);
    return next;
  }

  /// #4968 -- releases a payable held for a variance, as release_purchase_hold_v1 does (DKX11, DKD01, DK409).
  PurchaseObligation release(
    String obligationId, {
    required int revision,
    required String reason,
    required String requestId,
  }) {
    if (_b.settled[requestId] case final replay?) return replay;
    if (reason.trim().isEmpty) throw demoRefused(DkCode.dkx11, 'state why the held payable is released');
    final i = _b.row(obligationId);
    if (i < 0) throw demoRefused(DkCode.dkx11, 'unknown payable');
    final o = _b.payables[i].obligation;
    if (o.state != ObligationState.held) throw demoRefused(DkCode.dkd01, 'this payable is not held');
    if (o.revision != revision) throw demoRefused(DkCode.dk409, 'stale revision');
    final next = demoRestate(
      o,
      paid: o.paidCents,
      allocations: o.allocations,
      state: ObligationState.open,
      hold: ObligationHold(reason: o.hold.reason, expectedCents: o.hold.expectedCents, releaseReason: reason.trim()),
    );
    _b.store(i, next);
    return _b.settled[requestId] = next;
  }

  PurchaseState applyCreditNote(String purchaseId, int revision) {
    final i = _b.doc(purchaseId);
    final d = _b.held[i]; // RangeError for an unknown purchase
    if (d.summary.kind != PurchaseKind.creditNote ||
        d.summary.state != PurchaseState.draft ||
        d.revision != revision) {
      throw StateError('only a draft credit note is applied');
    }
    demoRefuseTaxOffRate(d);
    final p = _b.payables.indexWhere(
      (r) =>
          r.obligation.creditorKind == CreditorKind.supplier &&
          r.obligation.creditorName == d.supplierName &&
          r.obligation.remainingCents >= d.grossCents,
    );
    if (p < 0) throw StateError('the bill has no payable large enough');
    final o = _b.payables[p].obligation;
    _b.store(
      p,
      demoRestate(
        o,
        paid: o.paidCents + d.grossCents,
        allocations: [
          ...o.allocations,
          SettlementAllocation(
            id: demoCreditAllocationId(purchaseId),
            isReversal: false,
            isCredit: true,
            amountCents: d.grossCents,
            method: 'credit',
            reference: d.summary.reference,
            paidOn: WorkspaceTime.dateOf(_b.clock()),
          ),
        ],
      ),
    );
    _b.held[i] = demoInState(d, PurchaseState.approved);
    _b.approvedOn[purchaseId] = WorkspaceTime.dateOf(_b.clock());
    return PurchaseState.approved;
  }

  PurchaseObligation reverse({
    required String allocationId,
    required int revision,
    required String reason,
    required String requestId,
  }) {
    if (_b.settled[requestId] case final replay?) return replay;
    final i = _b.payables.indexWhere(
      (r) => r.obligation.allocations.any((a) => a.id == allocationId),
    );
    if (i < 0) throw StateError('unknown allocation');
    final o = _b.payables[i].obligation;
    final a = o.allocations.firstWhere((a) => a.id == allocationId);
    if (o.revision != revision) throw StateError('stale revision');
    if (!a.reversible || o.appliedInvoice != null) {
      throw StateError('this payment cannot be reversed');
    }
    final next = demoRestate(
      o,
      paid: o.paidCents - a.amountCents,
      allocations: demoReversed(o, a, reason),
    );
    _b.store(i, next);
    return _b.settled[requestId] = next;
  }
}
