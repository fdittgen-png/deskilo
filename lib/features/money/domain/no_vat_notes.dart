// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a printed document charges no VAT where the place of the customer decides it: the words of the seller's country where it has
// them, and beside them the language of the document when it is another.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart' show SupplyNature;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../core/jurisdiction/installed_invoice_rules.dart';
import 'supply_nature.dart';

/// What [invoice] sells to a customer outside the Union: goods, services or both. Services where it sells nothing there, or its lines
/// do not say it.
InvoiceSupplies suppliesOutsideUnion(Invoice invoice) {
  final natures = {
    for (final (total: _, :nature) in vatTotalsByNature(
      invoice.vatTotals.where((t) => t.category == 'G'),
      invoice.lines,
    ))
      nature,
  };
  if (!natures.contains(SupplyNature.goods)) return InvoiceSupplies.services;
  return natures.length == 1 ? InvoiceSupplies.goods : InvoiceSupplies.both;
}

/// The note of a document whose customer owes the VAT, for a seller in [country].
String printedReverseChargeNote(
  ReportStrings strings,
  String country, {
  String? asOf,
  required TaxReferenceSet reference,
}) => _withReader(
  reverseChargeNote(country, asOf: asOf, reference: reference, rules: installedNationalInvoiceRules),
  strings.noVatReverseCharge,
  strings,
);

/// The note of a document for a customer outside the Union that [sold] goods, services or both. The words of the tax reference speak
/// of a service: they stand where one is sold, and goods are named in the language of the document.
String printedOutsideUnionNote(
  ReportStrings strings,
  String country, {
  required InvoiceSupplies sold,
  String? asOf,
  required TaxReferenceSet reference,
}) {
  final service = statutoryNote('export', country, asOf: asOf, reference: reference);
  return switch (sold) {
    InvoiceSupplies.goods => strings.noVatGoodsExported,
    // the shared text prescribes nothing, so the sentence that names both is enough
    InvoiceSupplies.both => [if (service.own) service.text, strings.noVatGoodsAndServicesOutside].join('\n'),
    _ => _withReader(service, strings.noVatServicesOutside, strings),
  };
}

/// [note], and under it the same [inReaderLanguage] when the document is in a language the note is not written in. A document that
/// names no language has the note alone.
String _withReader(StatutoryNote note, String inReaderLanguage, ReportStrings strings) {
  final reader = strings.localeName?.split(RegExp('[-_]')).first.toLowerCase();
  if (reader == null || note.languages.contains(reader)) return note.text;
  return [if (note.text.isNotEmpty) note.text, inReaderLanguage].join('\n');
}

/// The sentences that free the goods of [invoice] of VAT, as they were frozen with it.
List<String> goodsReasonsOf(Invoice invoice) => {
  for (final t in invoice.vatTotals)
    if ((t.category == uncl5305UnionGoods || t.category == 'G') && t.exemptionReason.isNotEmpty) t.exemptionReason,
}.toList();

/// The statutory lines [mentions] of a document whose reason also says the sentences [goods] of its goods: beside services that have a
/// note of their own the goods keep theirs, and none is said twice.
Map<String, Object?> withGoodsReasons(Map<String, Object?> mentions, List<String> goods) => mentions.map((key, value) => MapEntry(
  key,
  key != 'exemption_reason' || goods.isEmpty
      ? value
      : [if ('$value'.isNotEmpty) value, ...goods.where((g) => !'$value'.contains(g))].join('\n'),
));
