// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The CII a Factur-X PDF embeds, kept apart from `invoice_documents.dart`
// (the PDF pipeline) so neither outgrows its length budget. A credit note
// cites the invoice it credits (BG-3, #4558).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_names.dart';
import '../../../core/jurisdiction/installed_invoice_rules.dart';
import '../../../core/jurisdiction/installed_payment_slips.dart';
import '../application/channel_einvoice_xml.dart';
import '../domain/invoice_line_text.dart';
import '../providers/money_providers.dart';
import '../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import 'business_shown.dart';
import 'document_pictures.dart';
import 'invoice_actions.dart' show requireWorkspaceTaxReference;
import 'invoice_document_locale.dart';
import 'invoice_documents.dart';
import 'report_facts_of.dart';

/// The structured e-invoice (CII) of [invoice], the XML a Factur-X PDF
/// embeds: the same positions, due date and terms the PDF prints. Everything
/// is read before the wait for the PDF's language.
Future<String> facturXmlOf(
  WidgetRef ref,
  Invoice invoice, {
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required String iban,
  required TaxReferenceSet reference,
}) async {
  final association = ref.read(sellerIsAssociationProvider);
  // #4558 -- BG-3 of a credit note, from the invoices as read (all of them)
  final archive = ref.read(invoicesProvider).value;
  final preceding = precedingInvoiceOf(invoice, archive);
  final deposits = depositInvoicesOf(invoice, archive);
  // #941 — the same due date and terms the PDF prints.
  final dueDate = invoiceDueAt(ref, invoice);
  // #1916 — an issued invoice states the terms frozen with it.
  final paymentTerms = invoice.legalClauses?.clauses.paymentTerms ??
      memberTermsFor(ref, invoice.memberId)?.paymentTerms ??
      '';
  final words = await documentStringsOf(
    invoiceDocumentLocale(ref, invoice),
  ); // #3850 the PDF's own
  return buildInvoiceCii(
    EInvoiceInput(
      paymentReferenceRules: installedPaymentReferenceRules,
      nationalRules: installedNationalInvoiceRules,
      invoice: invoice,
      preceding: preceding,
      deposits: deposits,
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
      dueDate: dueDate,
      paymentTerms: paymentTerms,
      reference: reference,
    ),
  );
}

/// FACTUR-X: one PDF that carries the EN 16931 invoice inside it (as CII,
/// the syntax the format mandates). A human opens it and sees the invoice;
/// a platform opens it and finds `factur-x.xml`. This is what French and
/// German small businesses actually hand to their platform.
Future<({List<int> bytes, String fileName})> buildFacturXFile(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice, {
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required String iban,
}) async {
  // Read once: the XML and the PDF both state this reference, whatever
  // happens to the context while the PDF is built.
  stopUnlessShown(ref, invoice.workspaceId);
  final reference = requireWorkspaceTaxReference(ref);
  // So is all it takes from the business: the person may change that during a wait. The two that are waited for read
  // theirs as they are called.
  final fetchedXml = facturXmlOf(ref, invoice,
      seller: seller, buyer: buyer, iban: iban, reference: reference)..ignore();
  final fetchedWords = invoiceWordsOf(ref, invoice)..ignore();
  final stamp = settledStampOf(ref, invoice);
  final memberTerms = memberTermsFor(ref, invoice.memberId);
  final people = invoicePrintPeopleOf(ref, invoice);
  final dueAt = invoiceDueAt(ref, invoice);
  final copy = rendersCopy(ref);
  final owed = owedNow(ref, invoice);
  final template = invoicePdfTemplateFor(ref);
  final workspace = ref.read(currentWorkspaceProvider).value;
  final xml = await fetchedXml;
  final settledIn = stamp(await fetchedWords);
  // PDF/A-3 cannot exist without an embedded output intent.
  final icc = await rootBundle.load('assets/pdf/sRGB2014.icc');
  stopUnlessShown(ref, invoice.workspaceId);
  if (!context.mounted) return (bytes: const <int>[], fileName: '');
  final pdf = await buildInvoicePdfFile(
    context,
    invoice,
    InvoicePdfFileOptions(reference: reference,
      // #920 — through layoutImage, so the shipped layouts' `logo`
      // resolves to whatever the owner actually called theirs.
      reportImage: DocumentPictures(ref, of: invoice.workspaceId).named,
      memberTerms: memberTerms,
      people: people,
    dueAt: dueAt,
    copy: copy,
    settledIn: settledIn,
    owed: owed,
    facturXml: xml,
    colorProfile: icc.buffer.asUint8List(),
    template: template,
    workspace: workspace));
  stopUnlessShown(ref, invoice.workspaceId);
  return (
    bytes: pdf.bytes,
    fileName: '${safeFileSlug('facturx ${invoice.number}')}.pdf',
  );
}
