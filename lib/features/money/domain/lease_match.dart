// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5235 -- which bills a month of a lease may be matched to, which of a bill's lines pays it, and the amount offered.
// The server decides (match_purchase_commitments_v1: a supplier bill awaiting approval or approved, of the space's
// currency, from the contract's own lessor, never above what the month or the line still expects); the dialog only
// offers what it would take, and never assumes a line.
import 'purchase.dart';

/// The bills of [all] a month may be matched to: supplier bills awaiting approval or approved, in [currency], and
/// from [lessorSupplierId] when the contract names its lessor.
List<PurchaseSummary> eligibleLeaseBills(
  Iterable<PurchaseSummary> all, {
  required String currency,
  String? lessorSupplierId,
}) => [
  for (final p in all)
    if (p.kind == PurchaseKind.bill &&
        (p.state == PurchaseState.pending || p.state == PurchaseState.approved) &&
        p.currency == currency &&
        (lessorSupplierId == null || p.supplierId == lessorSupplierId))
      p,
];

/// The line of a bill with [lines] that is matched: its only line, or the one the person chose ([chosen]) while the
/// bill still has it; null while a bill of several lines has none chosen.
int? leaseMatchLine(List<PurchaseLine> lines, int? chosen) {
  if (chosen != null && lines.any((l) => l.lineNo == chosen)) return chosen;
  return lines.length == 1 ? lines.single.lineNo : null;
}

/// The amount offered for a month that still expects [occurrenceRemainingCents] from a line of [lineGrossCents]: the
/// smaller of the two (the server further bounds it by what is left of the line).
int leaseMatchSuggestion({required int occurrenceRemainingCents, required int lineGrossCents}) =>
    occurrenceRemainingCents < lineGrossCents ? occurrenceRemainingCents : lineGrossCents;
