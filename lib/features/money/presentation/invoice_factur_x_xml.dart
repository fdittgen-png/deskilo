// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The CII a Factur-X PDF embeds, kept apart from `invoice_documents.dart`
// (the PDF pipeline) so neither outgrows its length budget. A credit note
// cites the invoice it credits (BG-3, #4558).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/jurisdiction/installed_invoice_rules.dart';
import '../../../core/jurisdiction/installed_payment_slips.dart';
import '../application/channel_einvoice_xml.dart';
import '../domain/invoice_line_text.dart';
import '../providers/money_providers.dart';
import 'invoice_document_locale.dart';
import 'invoice_documents.dart'
    show invoiceDocumentLocale, invoiceDueAt, memberTermsFor;

/// The structured e-invoice (CII) of [invoice], the XML a Factur-X PDF
/// embeds: the same positions, due date and terms the PDF prints.
String facturXmlOf(
  WidgetRef ref,
  Invoice invoice, {
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required String iban,
  required TaxReferenceSet reference,
}) {
  final association = ref.read(sellerIsAssociationProvider);
  final words = documentStringsOf(
    invoiceDocumentLocale(ref, invoice),
  ); // #3850 the PDF's own
  return buildInvoiceCii(
    EInvoiceInput(
      paymentReferenceRules: installedPaymentReferenceRules,
      nationalRules: installedNationalInvoiceRules,
      invoice: invoice,
      // #4558 -- BG-3 of a credit note, from the invoices as read (all of them)
      preceding: precedingInvoiceOf(invoice, ref.read(invoicesProvider).value),
      // #4162 -- the line each credit-note line credits, in the PDF's language
      creditedLineNote: words.creditedLine,
      seller: seller,
      buyer: buyer,
      iban: iban,
      lineText: (line) => invoiceLineTextFor(
        words,
        invoice,
        line,
        liveAssociation: association,
      ),
      // #941 — the same due date and terms the PDF prints.
      dueDate: invoiceDueAt(ref, invoice),
      // #1916 — an issued invoice states the terms frozen with it.
      paymentTerms:
          invoice.legalClauses?.clauses.paymentTerms ??
          memberTermsFor(ref, invoice.memberId)?.paymentTerms ??
          '',
      reference: reference,
    ),
  );
}
