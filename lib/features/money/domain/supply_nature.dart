// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the lines of an invoice sell, for the national formats and the reports: the one place that tells work on a building
// abroad and goods from a service, on a line and in the VAT totals of a document.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart' show SupplyNature;

/// What [line] sells. The materials of work on a building abroad are part of that work; a line of a deposit is what the
/// deposit is for; a line without commercial facts is a service.
SupplyNature supplyNatureOf(InvoiceLine line) {
  if (line.isWorkAbroad) return SupplyNature.workAbroad;
  final goods = line.exactFacts?.supply == CommercialSupply.goods || line.deposit?.asksFor == 'goods';
  return goods ? SupplyNature.goods : SupplyNature.service;
}

/// A VAT total of a document, or the part of it that is of one nature.
typedef VatTotalOfNature = ({InvoiceVatTotal total, SupplyNature nature});

/// [totals] with each one that carries no VAT cut by what its [lines] sell: a category holds a line at home and one abroad
/// alike, so it cannot say why the tax is missing. The parts come to the total; what no line accounts for is a service.
/// A taxed total stays whole.
List<VatTotalOfNature> vatTotalsByNature(Iterable<InvoiceVatTotal> totals, Iterable<InvoiceLine> lines) => [
  for (final total in totals)
    if (total.percent != 0 || total.vatCents != 0)
      (total: total, nature: SupplyNature.service)
    else
      ..._partsOf(total, lines.where((l) => l.vatPercent == 0 && l.vatCategory == total.category)),
];

/// [total] cut into the natures of [lines], the services first; whole when it is of one nature.
List<VatTotalOfNature> _partsOf(InvoiceVatTotal total, Iterable<InvoiceLine> lines) {
  final nets = <SupplyNature, int>{};
  for (final line in lines) {
    final nature = supplyNatureOf(line);
    if (nature != SupplyNature.service) nets[nature] = (nets[nature] ?? 0) + line.authoritativeNetCents;
  }
  nets.removeWhere((_, net) => net == 0);
  final rest = total.netCents - nets.values.fold<int>(0, (sum, net) => sum + net);
  if (nets.isEmpty) return [(total: total, nature: SupplyNature.service)];
  if (rest == 0 && nets.length == 1) return [(total: total, nature: nets.keys.single)];
  if (rest != 0) nets[SupplyNature.service] = rest;
  return [
    for (final nature in SupplyNature.values)
      if (nets[nature] case final net?)
        (
          total: InvoiceVatTotal(
            percent: total.percent,
            category: total.category,
            grossCents: net,
            netCents: net,
            vatCents: 0,
            exemptionReason: total.exemptionReason,
          ),
          nature: nature,
        ),
  ];
}
