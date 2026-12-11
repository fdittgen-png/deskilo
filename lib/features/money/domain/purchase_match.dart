// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4968 -- the match of purchasing in one place: what a receipt line may accept and reject against what was ordered,
// what the accepted goods come to at the ordered prices, what a supplier bill is matched against, and whether its
// difference is beyond the tolerance. The server applies the same rule (1152: record_purchase_order_receipt_v1's line
// checks, purchase_order_expected_cents, purchase_variance_hold); the app, the Demo and the next steps of the match
// (#4954, #4963, #4964) call these functions and never restate them.
//
// Pure Dart: no Flutter, no l10n.
library;

/// What keeps a receipt line from being recorded, in the order the server checks it (DKX12's `problem`).
enum ReceiptLineProblem {
  /// Nothing accepted nor rejected, or a quantity below zero.
  quantity('quantity'),

  /// Goods rejected without a reason.
  reason('reason'),

  /// Accepted plus rejected beyond what is left of the order line.
  moreThanOrdered('more_than_ordered');

  const ReceiptLineProblem(this.wire);

  /// The server's word in the refusal's detail.
  final String wire;

  static ReceiptLineProblem? fromWire(String? wire) {
    for (final p in values) {
      if (p.wire == wire) return p;
    }
    return null;
  }
}

/// What is still to arrive of an order line of [ordered]: neither received nor rejected; never below zero.
double receiptLineLeft({
  required double ordered,
  required double received,
  required double rejected,
}) {
  final left = ordered - received - rejected;
  return left > 0 ? left : 0;
}

/// Whether a delivery may accept [accepting] and reject [rejecting] (with [reason]) of an order line of [ordered]
/// that has [received] and [rejected] so far; null when it may.
ReceiptLineProblem? receiptLineProblem({
  required double ordered,
  required double received,
  required double rejected,
  required double accepting,
  double rejecting = 0,
  String reason = '',
}) {
  if (accepting < 0 || rejecting < 0 || accepting + rejecting <= 0) return ReceiptLineProblem.quantity;
  if (rejecting > 0 && reason.trim().isEmpty) return ReceiptLineProblem.reason;
  if (received + rejected + accepting + rejecting > ordered) return ReceiptLineProblem.moreThanOrdered;
  return null;
}

/// One order line as the match reads it: what was accepted, at what unit price (minor units, before VAT).
typedef AcceptedLine = ({double accepted, int unitPriceCents});

/// What the accepted goods come to at the ordered prices, before VAT: each line rounded to the minor unit. Rejected
/// goods are never counted.
int acceptedGoodsCents(Iterable<AcceptedLine> lines) =>
    lines.fold(0, (sum, l) => sum + (l.accepted * l.unitPriceCents).round());

/// What a supplier bill is matched against: what the accepted goods come to, less what the order's earlier approved
/// bills already charged ([billedBeforeCents]); never below zero.
int expectedPayableCents({required int acceptedCents, int billedBeforeCents = 0}) {
  final left = acceptedCents - billedBeforeCents;
  return left > 0 ? left : 0;
}

/// What a bill line counts before VAT in the match: its net, or for a line captured gross-only its gross less its tax
/// (never left out, so a bill errs to a hold). The server sums the same (1152, purchase_variance_hold).
int lineNetCents({int? netCents, required int grossCents, int? taxCents}) => netCents ?? grossCents - (taxCents ?? 0);

/// Whether a bill of [billedNetCents] matched against [expectedCents] is held: its difference is more than
/// [tolerancePercent] of what was expected, or it is in another currency than the order and cannot be compared.
bool varianceHeld({
  required int billedNetCents,
  required int expectedCents,
  required int tolerancePercent,
  bool sameCurrency = true,
}) =>
    !sameCurrency || (billedNetCents - expectedCents).abs() * 100 > tolerancePercent * expectedCents;

/// The key a supplier invoice reference is compared by, per supplier and business: case and surrounding spaces aside;
/// null for a blank reference, which is never compared (1152's purchase_documents_reference_unique, DKX09).
String? supplierReferenceKey(String reference) {
  final key = reference.trim().toLowerCase();
  return key.isEmpty ? null : key;
}
