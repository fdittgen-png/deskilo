// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2362 -- how an invoice of a seller in the United States reads: prices are
// quoted net and the tax is stated apart, per jurisdiction, with no VAT wording.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

extension InvoiceSalesTax on Invoice {
  /// Priced by a sales tax: some total carries a jurisdiction.
  bool get isSalesTax => vatTotals.any((total) => total.isSalesTax);

  /// The price [line] quotes: its net on a sales-tax invoice, else its amount.
  int quotedCents(InvoiceLine line) =>
      isSalesTax ? line.netCents ?? line.amountCents : line.amountCents;
}

/// The certificate every exempt-by-certificate total cites, once each.
List<String> exemptionCertificateLines(
  List<InvoiceVatTotal> totals,
  String caption,
) {
  final seen = <String>{};
  for (final total in totals) {
    if (total.exemptionBasis != 'certificate') continue;
    final number = '${total.certificate['number'] ?? ''}'.trim();
    if (number.isEmpty) continue;
    final state = '${total.certificate['state'] ?? ''}'.trim();
    seen.add('$caption $number${state.isEmpty ? '' : ' ($state)'}');
  }
  return seen.toList();
}
