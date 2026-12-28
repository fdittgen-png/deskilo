// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The XML a network takes for an invoice, from the inputs the download uses.
import 'dart:async';
import 'dart:convert' show utf8;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_names.dart';
import '../../../core/jurisdiction/installed_invoice_rules.dart';
import '../../../core/jurisdiction/installed_payment_slips.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../application/channel_einvoice_xml.dart';
import '../domain/invoice_line_text.dart';
import '../providers/money_providers.dart';
import 'invoice_actions.dart'
    show requireWorkspaceTaxReference;
import 'invoice_document_locale.dart';
import 'invoice_documents.dart';

/// #2358 — the network's own syntax, from the inputs the download uses;
/// #3850 — in the invoice's own language; #4558 — a credit note cites the
/// invoice it credits. Every input is read BEFORE the first await; only a
/// credit note (or a KSeF correction) waits for the archive.
Future<({List<int> bytes, String fileName})> channelXmlFile(
  WidgetRef ref,
  EInvoiceFormat format,
  Invoice invoice, {
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required String iban,
}) async {
  final said = documentStringsOf(invoiceDocumentLocale(ref, invoice))..ignore();
  final association = ref.read(sellerIsAssociationProvider);
  final archive = ref.read(invoicesProvider.future)..ignore();
  final dueDate = invoiceDueAt(ref, invoice);
  final terms = invoice.legalClauses?.clauses.paymentTerms ??
      memberTermsFor(ref, invoice.memberId)?.paymentTerms ??
      '';
  final reference = requireWorkspaceTaxReference(ref);
  final madeOn = isoDay(businessDayOf(ref.read(businessCalendarProvider), ref.read(clockProvider).now()));
  final words = await said;
  final input = EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: invoice,
    seller: seller,
    buyer: buyer,
    iban: iban,
    lineText: (line) =>
        invoiceLineTextFor(words, invoice, line, liveAssociation: association),
    dueDate: dueDate,
    paymentTerms: terms,
    reference: reference,
    preceding: await precedingInvoiceForSend(invoice, () => archive),
    deposits: await depositInvoicesForSend(invoice, () => archive),
    creditedLineNote: words.creditedLine,
  );
  final xml = buildChannelEInvoiceXml(
    format,
    input,
    madeOn: madeOn,
    correctedIssuedAt: await correctedIssuedAtForSend(
      format,
      invoice,
      () => archive,
    ),
  );
  return (
    bytes: utf8.encode(xml),
    fileName: '${safeFileSlug('${format.name} ${invoice.number}')}.xml',
  );
}
