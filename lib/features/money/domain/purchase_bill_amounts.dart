// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one line of a supplier's bill comes to: the paper prints the amount with VAT, the rate and mostly the tax; the net
// amount and what may be deducted follow from them. The form, the draft and the Demo work them out here.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'purchase_tax_points.dart';

/// A line's amount before VAT, its VAT and the part of it that may be deducted, in minor units.
typedef BillLineAmounts = ({int netCents, int taxCents, int deductibleCents});

/// What a line of [grossCents], VAT of [percent] included, comes to when [deductiblePct] percent of its VAT may be deducted.
/// [taxCents] is the VAT printed on the paper, where it differs from the one worked out ([billTaxFits]). A [percent] of 0 is
/// "No VAT", whatever the other two say.
BillLineAmounts billLineAmounts({required int grossCents, required double percent, required double deductiblePct, int? taxCents}) {
  if (percent <= 0) return (netCents: grossCents, taxCents: 0, deductibleCents: 0);
  final tax = taxCents ?? grossCents - vatSplit(grossCents, percent).netCents;
  return (
    netCents: grossCents - tax,
    taxCents: tax,
    deductibleCents: deductibleTaxOf(tax, deductiblePct),
  );
}

/// The part of the VAT [taxCents] that may be deducted when [deductiblePct] percent of it may, rounded as the server does.
int deductibleTaxOf(int taxCents, double deductiblePct) => (taxCents * deductiblePct.clamp(0, 100) / 100).round();

/// Whether [taxCents] may stand on a line of [grossCents] at [percent]: at most one cent off, as the server checks when the
/// bill is sent.
bool billTaxFits({required int grossCents, required double percent, required int taxCents}) =>
    taxCents >= 0 && taxCents <= grossCents && !purchaseTaxOffRate(grossCents, percent, taxCents);

/// The percent of [taxCents] that [deductibleCents] is, as a person would have typed it: the roundest one that gives these
/// very cents. Null where the line has no tax, or nobody said what may be deducted.
double? deductibleShareOf({required int? taxCents, required int? deductibleCents}) {
  if (taxCents == null || taxCents <= 0 || deductibleCents == null) return null;
  final exact = deductibleCents * 100 / taxCents;
  final round = [
    for (final step in const [10, 5, 1]) ((exact / step).round() * step).toDouble(),
    for (final parts in const [10, 100]) (exact * parts).round() / parts,
  ];
  for (final share in round) {
    if ((taxCents * share / 100).round() == deductibleCents) return share;
  }
  return exact;
}
