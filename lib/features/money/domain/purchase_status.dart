// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2577 C2 — a purchase document is three questions answered apart, never
// one blended status: was it approved, is what it created settled, and is
// its accounting and tax qualified. An approved expense whose credit landed
// on the member's account is SETTLED by that credit, never "paid"; a
// document the space paid at once owes nobody anything.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'purchase.dart';

/// Where the document stands as a document.
enum PurchaseApproval {
  draft,
  waiting,
  approved,
  rejected,
  cancelled,

  /// #3730 — a state this app does not know: no decision is offered.
  unknown,
}

/// What became of what it made the space owe.
enum PurchaseSettlement {
  /// Nobody is owed anything: the space paid at once, or the document was rejected or cancelled.
  nothingOwed,

  /// #5002 -- a draft or a document waiting for its decision: what it lists is owed once it is approved.
  owedOnceApproved,
  unpaid,
  partlySettled,
  settled,
}

/// Whether its accounting and tax are qualified.
enum PurchaseQualification {
  qualified,

  /// A line nobody classified (day-to-day use, equipment, …).
  needsReview,

  /// A taxed line whose recoverable share was not stated.
  taxNotQualified,

  /// Filed before the purchase document existed: unverified.
  unverified,
}

typedef PurchaseStatus = ({
  PurchaseApproval approval,
  PurchaseSettlement settlement,
  PurchaseQualification qualification,
});

/// The three answers for [detail].
PurchaseStatus purchaseStatusOf(PurchaseDetail detail) {
  final approval = switch (detail.summary.state) {
    PurchaseState.draft => PurchaseApproval.draft,
    PurchaseState.pending => PurchaseApproval.waiting,
    PurchaseState.approved => PurchaseApproval.approved,
    PurchaseState.rejected => PurchaseApproval.rejected,
    PurchaseState.cancelled => PurchaseApproval.cancelled,
    PurchaseState.unknown => PurchaseApproval.unknown,
  };
  final owed = [
    for (final o in detail.obligations)
      if (o.state != ObligationState.cancelled) o,
  ];
  final total = owed.fold<int>(0, (s, o) => s + o.amountCents);
  final remaining = owed.fold<int>(0, (s, o) => s + o.remainingCents);
  // A state this app does not know is not read as "not approved": what it
  // owes is what the server listed.
  final settlement =
      total > 0 && (approval == PurchaseApproval.draft || approval == PurchaseApproval.waiting)
      ? PurchaseSettlement.owedOnceApproved
      : (approval != PurchaseApproval.approved &&
              approval != PurchaseApproval.unknown) ||
          total == 0
      ? PurchaseSettlement.nothingOwed
      : remaining == 0
      ? PurchaseSettlement.settled
      : remaining < total
      ? PurchaseSettlement.partlySettled
      : PurchaseSettlement.unpaid;
  final qualification = detail.summary.legacy
      ? PurchaseQualification.unverified
      : detail.lines.any((l) => l.recognitionKind == 'unresolved')
      ? PurchaseQualification.needsReview
      : detail.lines.any(
          (l) =>
              l.taxStated && l.taxCents != 0 && l.recoverableTaxCents == null,
        )
      ? PurchaseQualification.taxNotQualified
      : PurchaseQualification.qualified;
  return (
    approval: approval,
    settlement: settlement,
    qualification: qualification,
  );
}

/// Where a supplier's bill stands, as one word.
enum BillStateKind {
  draft,
  waiting,
  onHold,
  toPay,
  paid,

  /// Nothing is left, and a credit note took the last of it.
  settledByCredit,

  /// The supplier's invoice took the place of a bill the app wrote; said of the bill and of the document that withdraws it.
  withdrawn,

  /// Approved, while what it made the space owe is not known to the reader.
  approved,
  rejected,
  cancelled,

  /// A state this app does not know.
  unknown,

  /// A credit note, or the receipt of something a member paid: it has words of its own.
  otherDocument,
}

/// The one state of a supplier's bill with what its next step needs. What the server did not say is null, never guessed.
class BillState {
  const BillState(
    this.kind, {
    this.waits,
    this.leftCents,
    this.partly = false,
    this.dueOn,
    this.paidOn,
    this.expectedCents,
    this.supplierOwesCents = 0,
    this.replacedBy = '',
  });

  final BillStateKind kind;

  /// Who can approve a waiting bill; null when nobody asked the server.
  final DecisionWaits? waits;

  /// What is left to pay; null before the approval and once nothing is owed.
  final int? leftCents;

  /// Whether a part of a bill to pay is settled already.
  final bool partly;

  /// The day a bill to pay is due.
  final DateTime? dueOn;

  /// The day of the last payment of a paid bill.
  final DateTime? paidOn;

  /// What the accepted goods came to, on a bill held because it differs from them.
  final int? expectedCents;

  /// What the supplier still owes because the credit notes took more than was left.
  final int supplierOwesCents;

  /// The number of the invoice that took the place of a withdrawn bill; '' when it has none.
  final String replacedBy;
}

/// The one state of [bill], for its page, the list and the supplier's page. [claims] is what it made the space owe; null
/// while that is not read. [waits] names who can approve it, where the server was asked.
BillState billStateOf(PurchaseSummary bill, List<PurchaseObligation>? claims, {DateTime? dueOn, DecisionWaits? waits}) {
  if (bill.withdrawal case final w?) return BillState(BillStateKind.withdrawn, replacedBy: w.invoiceReference);
  if (bill.kind != PurchaseKind.bill) return const BillState(BillStateKind.otherDocument);
  return switch (bill.state) {
    PurchaseState.draft => const BillState(BillStateKind.draft),
    PurchaseState.pending => BillState(BillStateKind.waiting, waits: waits),
    PurchaseState.rejected => const BillState(BillStateKind.rejected),
    PurchaseState.cancelled => const BillState(BillStateKind.cancelled),
    PurchaseState.unknown => const BillState(BillStateKind.unknown),
    PurchaseState.approved => owedStateOf([
      for (final c in claims ?? const <PurchaseObligation>[])
        if (c.state != ObligationState.cancelled) c,
    ], dueOn),
  };
}

/// The state of an approved bill that made the space owe [claims].
BillState owedStateOf(List<PurchaseObligation> claims, [DateTime? dueOn]) {
  if (claims.isEmpty) return const BillState(BillStateKind.approved);
  if (claims.map((c) => c.withdrawal).nonNulls.firstOrNull case final w?) {
    return BillState(BillStateKind.withdrawn, replacedBy: w.invoiceReference);
  }
  final left = claims.fold<int>(0, (sum, c) => sum + c.remainingCents);
  for (final c in claims) {
    if (c.state == ObligationState.held) {
      return BillState(BillStateKind.onHold, leftCents: left, expectedCents: c.hold.expectedCents);
    }
  }
  if (left > 0) {
    return BillState(
      BillStateKind.toPay,
      leftCents: left,
      partly: left < claims.fold<int>(0, (sum, c) => sum + c.amountCents),
      dueOn: dueOn ?? claims.map((c) => c.dueOn).nonNulls.firstOrNull,
    );
  }
  // A payment taken back and the entry that took it back settle nothing.
  final standing = [
    for (final c in claims)
      for (final a in c.allocations)
        if (!a.isReversal && !a.reversed) a,
  ];
  final notes = [for (final c in claims) ...c.creditNotes];
  if (notes.any((n) => n.owedCents > 0) || (standing.isNotEmpty && standing.last.isCredit)) {
    return BillState(BillStateKind.settledByCredit, supplierOwesCents: notes.fold(0, (sum, n) => sum + n.leftCents));
  }
  final days = [
    for (final a in standing)
      if (!a.isCredit) ?a.paidOn,
  ]..sort();
  return BillState(BillStateKind.paid, paidOn: days.lastOrNull);
}
