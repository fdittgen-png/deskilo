// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the VAT of a bill still has to be stated, and what the sheet that states it starts at.
import 'purchase.dart';
import 'purchase_bill_amounts.dart';
import 'purchase_bill_presets.dart';
import 'purchase_tax_points.dart';

/// What keeps the VAT of [detail] from being right that a person can state here: rate, share or date. Null when nothing does,
/// for a member's receipt, and for a document that has no VAT.
VatLeftOutReason? purchaseTaxToState(PurchaseDetail detail) {
  final summary = detail.summary;
  if (summary.kind == PurchaseKind.memberReceipt || summary.legacy) return null;
  final problem = purchaseTaxProblem(detail);
  if (problem != null) return problem.blocksLedger ? problem : null;
  final undated = summary.originalDate == null && summary.receivedOn == null;
  return undated && detail.taxCents > 0 ? VatLeftOutReason.noDate : null;
}

/// The rate the sheet shows first for [line]: its own; else the first of the [preset] and the [rates] of the business that
/// gives the VAT printed on the paper; else the one of the [preset]. Null leaves the choice to the person: the paper has VAT
/// but the preset says there is none.
double? purchaseTaxStartRate(PurchaseLine line, {required BillVatPreset preset, required Iterable<double> rates}) {
  final tax = line.taxCents;
  final own = line.taxRatePercent;
  if (own != null && (own > 0 || (tax ?? 0) == 0)) return own;
  if (tax == null) return preset.percent;
  if (tax == 0) return 0;
  for (final percent in [?preset.percent, ...rates]) {
    if (percent > 0 && billTaxFits(grossCents: line.grossCents, percent: percent, taxCents: tax)) return percent;
  }
  return preset.isNoVat ? null : preset.percent;
}
