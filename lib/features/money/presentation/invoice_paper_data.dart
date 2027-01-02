// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the paper of an invoice is filled with. The file and the preview on the
// screen ask here, so neither can say what the other leaves out.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../domain/credit_note_paper.dart';
import '../domain/report_data.dart';
import '../domain/report_data_balance.dart';
import 'invoice_pdf_file_options.dart';

/// The data of [invoice] as its paper says it with [options], in the words
/// [said] of the document: the invoice's own, who issued it and for whom, and
/// what is still owed.
Map<String, Object?> invoicePaperData(ReportStrings said, Invoice invoice, InvoicePdfFileOptions options) => {
  ...invoiceReportData(
    said,
    invoice,
    memberTerms: options.memberTerms,
    proforma: options.proforma,
    copy: options.copy,
    workspace: options.workspace,
    dueAt: options.dueAt,
    memberCapacity: options.memberCapacity,
    reference: options.reference,
  ),
  ...options.people.data,
  ...invoiceBalanceData(said, invoice.currency, options.balance),
  ...creditNotePaperData(invoice, credited: options.credited, dateLocale: said.documentDateLocale),
};
