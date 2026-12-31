// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4968 -- the match of purchasing in one place: what a receipt line may accept and reject against what was ordered,
// what the accepted goods come to at the ordered prices, what a supplier bill is matched against, and whether its
// difference is beyond the tolerance. The server applies the same rule (1152: record_purchase_order_receipt_v1's line
// checks, purchase_order_expected_cents, purchase_variance_hold); the app, the Demo and the next steps of the match
// (#4954, #4963, #4964) call these functions and never restate them.
//
// #4963 -- every receipt quantity is an ExactQuantity: decoded once (orderQuantityOf), left, checked and sent exactly.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, exactQuantityScale;

// #4964 -- the line-level comparison of a bill with its order, beneath the variance.
export 'purchase_line_match.dart';

/// What keeps a receipt line from being recorded, in the order the server checks it (DKX12's `problem`).
enum ReceiptLineProblem {
  /// Nothing accepted nor rejected, or a quantity below zero.
  quantity('quantity'),

  /// Goods rejected without a reason.
  reason('reason'),

  /// Accepted plus rejected beyond what is left of the order line.
  moreThanOrdered('more_than_ordered'),

  /// A quantity with more than six decimals (#4973): the app sends exact quantities, an older writer may not.
  scale('scale'),

  /// The line is named twice in one delivery.
  duplicate('duplicate');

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

/// #4963 -- a quantity of a purchase order as the server sends it (a JSON number, or its text) in the exact type,
/// once, here: every receipt quantity is compared and subtracted exactly from then on, so 0.3 less 0.1 leaves 0.2,
/// never 0.19999999999999998. A number has at most the six decimals of the stock ledger's `numeric(18,6)`; a binary
/// float carries noise past them, which goes as the column would round it. Absent is none; anything else is no
/// quantity and is refused, never read as zero.
ExactQuantity orderQuantityOf(Object? raw) {
  if (raw == null) return ExactQuantity.zero;
  final text = switch (raw) {
    final num n when n.isFinite => n.toStringAsFixed(exactQuantityScale),
    final String s => ExactQuantity.tryParse(s).value?.text ?? double.tryParse(s)?.toStringAsFixed(exactQuantityScale),
    _ => null,
  };
  if (text == null) throw FormatException('a purchase order quantity is a number', raw);
  return ExactQuantity.tryParse(text).value ?? (throw FormatException('a purchase order quantity is out of range', raw));
}

/// What is still to arrive of an order line of [ordered]: neither received nor rejected; never below zero.
ExactQuantity receiptLineLeft({
  required ExactQuantity ordered,
  required ExactQuantity received,
  required ExactQuantity rejected,
}) {
  final left = ordered - received - rejected;
  return left.isNegative ? ExactQuantity.zero : left;
}

/// Whether a delivery may accept [accepting] and reject [rejecting] (with [reason]) of an order line of [ordered]
/// that has [received] and [rejected] so far; null when it may. Exact: what is left is accepted to the last
/// millionth, and a millionth more is refused, with no tolerance either way (#4963).
ReceiptLineProblem? receiptLineProblem({
  required ExactQuantity ordered,
  required ExactQuantity received,
  required ExactQuantity rejected,
  required ExactQuantity accepting,
  ExactQuantity? rejecting,
  String reason = '',
}) {
  final refused = rejecting ?? ExactQuantity.zero;
  if (accepting.isNegative || refused.isNegative || (accepting + refused) <= ExactQuantity.zero) {
    return ReceiptLineProblem.quantity;
  }
  if (refused > ExactQuantity.zero && reason.trim().isEmpty) return ReceiptLineProblem.reason;
  if (received + rejected + accepting + refused > ordered) return ReceiptLineProblem.moreThanOrdered;
  return null;
}

/// One order line as the match reads it: what was accepted, at what unit price (minor units).
typedef AcceptedLine = ({ExactQuantity accepted, int unitPriceCents});

final BigInt _micro = BigInt.from(10).pow(exactQuantityScale);

/// What the accepted goods come to at the ordered prices, before VAT: each line rounded to the minor unit, half away
/// from zero as the server's `round(numeric)`, from the exact quantity. Rejected goods are never counted.
int acceptedGoodsCents(Iterable<AcceptedLine> lines) => lines.fold(0, (sum, l) {
  return sum + roundedHalfUp(l.accepted.micro * BigInt.from(l.unitPriceCents), _micro);
});

/// [value] over [divisor] as a whole number, half away from zero as the server's `round(numeric)`.
int roundedHalfUp(BigInt value, BigInt divisor) {
  final rounded = (value.abs() * BigInt.two + divisor) ~/ (divisor * BigInt.two);
  return (value.isNegative ? -rounded : rounded).toInt();
}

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
/// [tolerancePercent] of what was expected and the [roundingCents] that rounding explains, or it is in another currency than
/// the order and cannot be compared.
bool varianceHeld({
  required int billedNetCents,
  required int expectedCents,
  required int tolerancePercent,
  bool sameCurrency = true,
  int roundingCents = 0,
}) =>
    !sameCurrency ||
    (billedNetCents - expectedCents).abs() * 100 > tolerancePercent * expectedCents + 100 * roundingCents;

/// The key a supplier invoice reference is compared by, per supplier and business: case and surrounding spaces aside;
/// null for a blank reference, which is never compared (1152's purchase_documents_reference_unique, DKX09).
String? supplierReferenceKey(String reference) {
  final key = reference.trim().toLowerCase();
  return key.isEmpty ? null : key;
}
