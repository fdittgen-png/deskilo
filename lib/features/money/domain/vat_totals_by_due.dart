// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When the VAT totals of an issued document fall due, for the national formats that state it. It reads what the document
// froze when it was issued, as the printed sentence does (`exigibilityMention`), so paper and file cannot disagree.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart' show SupplyNature;

import 'supply_nature.dart';

/// A VAT total of a document, or the part of it that is of one nature and falls due by one rule.
typedef VatTotalDue = ({InvoiceVatTotal total, SupplyNature nature, bool whenPaid});

/// Whether the VAT of [invoice] waited for the money when a seller of [regime] issued it. A document that froze nothing
/// says no: the choice of today is not its own.
bool issuedOnCashAccounting(Invoice invoice, VatRegime regime) =>
    regime == VatRegime.vatRegistered && (invoice.legalClauses?.onPaymentBasis ?? false);

/// [totals] of [invoice] by what they sell ([vatTotalsByNature]) and, for a seller of [regime], by when they fall due: a
/// taxed total that waits for the money is cut where the goods in it fall due with their delivery. The parts come to the
/// total. A total without VAT has nothing to fall due.
List<VatTotalDue> vatTotalsByDue(Iterable<InvoiceVatTotal> totals, Invoice invoice, VatRegime regime) {
  final cash = issuedOnCashAccounting(invoice, regime);
  return [
    for (final (:total, :nature) in vatTotalsByNature(totals, invoice.lines))
      if (!cash || total.percent == 0)
        (total: total, nature: nature, whenPaid: false)
      else
        for (final (:part, :whenPaid) in _cut(total, invoice)) (total: part, nature: nature, whenPaid: whenPaid),
  ];
}

/// [total] as the part that waits for the money and the part of the goods, each only where it has an amount.
Iterable<({InvoiceVatTotal part, bool whenPaid})> _cut(InvoiceVatTotal total, Invoice invoice) sync* {
  final net = invoice.datesGoodsApart ? invoice.deliveryNetOf(total.percent, total.category) : 0;
  final vat = invoice.datesGoodsApart ? invoice.deliveryVatOf(total.percent, total.category) : 0;
  if (net == 0 && vat == 0) {
    yield (part: total, whenPaid: true);
    return;
  }
  final waits = _part(total, total.netCents - net, total.vatCents - vat);
  if (waits.netCents != 0 || waits.vatCents != 0) yield (part: waits, whenPaid: true);
  yield (part: _part(total, net, vat), whenPaid: false);
}

/// The part of [total] with these amounts.
InvoiceVatTotal _part(InvoiceVatTotal total, int net, int vat) => InvoiceVatTotal(
  percent: total.percent,
  category: total.category,
  grossCents: net + vat,
  netCents: net,
  vatCents: vat,
  exemptionReason: total.exemptionReason,
);
