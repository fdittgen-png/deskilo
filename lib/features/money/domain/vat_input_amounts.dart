// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The input VAT of a period: what the confirmed expenses and the approved bills and credit notes of suppliers deduct, each
// on the day it counts. The SQL twin is `vat_input_amounts`; `vat_return_parity_test.dart` holds both to one set of
// figures.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchase.dart';
import 'purchase_tax_points.dart';
import 'vat_input.dart';

/// Deductible tax, or the acquisition tax owed on a purchase from abroad ([acquisition]), of one document on one day at
/// one rate. The tax is [grossCents] less [netCents]; both are negative on a credit note.
class VatInputAmount {
  const VatInputAmount({
    required this.documentId,
    required this.on,
    required this.percent,
    required this.category,
    required this.grossCents,
    required this.netCents,
  });

  /// The category of acquisition tax, which the return files among the tax due.
  static const acquisitionCategory = 'acquisition';

  /// The expense, or the purchase document of a supplier.
  final String documentId;
  final DateTime on;
  final double percent;

  /// `S`, `asset` for equipment, or [acquisitionCategory].
  final String category;
  final int grossCents;
  final int netCents;

  int get vatCents => grossCents - netCents;
  bool get acquisition => category == acquisitionCategory;
}

/// A confirmed expense as the return reads it: its tax point, its amount and the VAT it states ([percent] 0: none).
/// [receipt] holds the lines of the receipt it was filed with, which count when the expense itself states no rate.
typedef VatExpense = ({
  String id,
  DateTime on,
  int amountCents,
  double percent,
  double deductiblePct,
  bool asset,
  bool acquisition,
  List<PurchaseLine> receipt,
});

/// What [expenses] and [purchases] deduct or owe. A purchase in another currency than [functional] is converted at its
/// rate in [rates], by document id. A document an expense carries counts with the expense, once.
List<VatInputAmount> vatInputAmountsOf({
  Iterable<VatExpense> expenses = const [],
  Iterable<PurchaseDetail> purchases = const [],
  String? functional,
  Map<String, FxRate> rates = const {},
}) => [
  for (final e in expenses) ..._ofExpense(e),
  for (final d in purchases)
    ..._summed(d.summary.id, [
      for (final t in purchaseTaxPointsOf(d, functional: functional, rate: rates[d.summary.id]))
        (on: t.on, percent: t.percent, category: t.category, net: t.netCents, tax: t.deductibleCents),
    ]),
];

/// What the expense [e] deducts, and the acquisition tax it owes when its supplier is abroad.
List<VatInputAmount> _ofExpense(VatExpense e) {
  final category = e.asset ? 'asset' : 'S';
  if (e.percent <= 0) {
    return _summed(e.id, [
      for (final l in e.receipt)
        if ((l.taxRatePercent ?? 0) > 0 && (l.taxCents ?? 0) > 0)
          if (l.recoverableTaxCents case final tax?)
            (
              on: e.on,
              percent: l.taxRatePercent!,
              category: l.purpose == PurchasePurpose.asset ? 'asset' : 'S',
              net: l.netCents ?? l.grossCents - l.taxCents!,
              tax: tax,
            ),
    ]);
  }
  if (!e.acquisition) {
    final s = vatInputSplit(e.amountCents, e.percent, e.deductiblePct);
    return [_amount(e.id, e.on, e.percent, category, s.netCents, s.deductibleCents)];
  }
  final s = vatAcquisitionSplit(e.amountCents, e.percent, e.deductiblePct);
  return [
    _amount(e.id, e.on, e.percent, category, e.amountCents, s.deductibleCents),
    _amount(e.id, e.on, e.percent, VatInputAmount.acquisitionCategory, e.amountCents, s.taxCents),
  ];
}

/// [parts] of the document [id] summed per day, rate and category; a sum of nothing is left out.
List<VatInputAmount> _summed(
  String id,
  List<({DateTime on, double percent, String category, int net, int tax})> parts,
) {
  final sums = <(DateTime, double, String), (int, int)>{};
  for (final p in parts) {
    final seen = sums[(p.on, p.percent, p.category)] ?? (0, 0);
    sums[(p.on, p.percent, p.category)] = (seen.$1 + p.net, seen.$2 + p.tax);
  }
  return [
    for (final MapEntry(key: (on, percent, category), value: (net, tax)) in sums.entries)
      if (net != 0 || tax != 0) _amount(id, on, percent, category, net, tax),
  ];
}

/// The amount of [net] and [tax].
VatInputAmount _amount(String id, DateTime on, double percent, String category, int net, int tax) => VatInputAmount(
  documentId: id,
  on: on,
  percent: percent,
  category: category,
  grossCents: net + tax,
  netCents: net,
);
