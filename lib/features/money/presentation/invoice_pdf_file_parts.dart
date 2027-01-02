// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/invoice_national_mentions.dart' show documentReasonLine;
import '../domain/invoice_pdf.dart';
import '../domain/invoice_report.dart';
import '../domain/invoice_sales_tax.dart';
import 'period_label.dart';
import 'report_strings_l10n.dart' show reportStringsOf;

/// The words the invoice PDF prints, in the document's language: [l10n] and
/// its [localeName], never the interface's.
InvoicePdfStrings invoicePdfStringsOf(
  Invoice invoice, {
  required String settledIn,
  required bool development,
  required AppLocalizations l10n,
  required String localeName,
}) {
  final words = l10n;
  final printLocale = localeName;
  final dateFormat = DateFormat.yMMMd(printLocale);
  final voidedAt = invoice.voidedAt;
  final voidedLabel = voidedAt == null
      ? ''
      : words.invoicePdfVoidedOn(dateFormat.format(voidedAt));
  return InvoicePdfStrings(
    // #508 — a NEGATIVE document is titled as the credit note it is.
    invoiceTitle: invoice.isCreditNote
        ? words.invoicePdfCreditNote
        : invoice.isDepositInvoice
        ? words.invoicePdfDeposit
        : invoice.isFinalInvoice
        ? words.invoicePdfFinal
        : words.invoicePdfTitle,
    issuedOn: words.invoicePdfIssuedOn,
    issuedBy: words.invoicePdfIssuedBy,
    billedTo: words.invoicePdfBilledTo,
    total: words.invoiceBalance,
    signature: words.invoicePdfSignature,
    voided: voidedLabel,
    // The archive row's own word for it — one term, everywhere.
    voidedWatermark: words.invoiceVoidedChip,
    proforma: words.invoicePdfProforma,
    copy: words.invoicePdfCopy,
    // #831 — a regrouped source says where it went.
    settledIn: settledIn,
    // #917 — a document printed by a development workspace says so
    // across the page, above every other stamp it could carry.
    development: development ? (words.developmentWatermark) : '',
    replaces: words.invoicePdfReplaces,
    description: words.invoicePdfDescription,
    charges: invoice.isSalesTax ? words.reportColTotal : words.invoicePdfTotalGross,
    payments: words.invoicePdfPayments,
    net: words.vatPdfNet,
    vat: words.vatPdfVat,
    subtotal: words.invoicePdfSubtotal,
    exemptCertificate: words.invoicePdfExemptCertificate,
    annex: words.invoicePdfAnnex,
    attendance: words.invoicePdfAttendance,
    activity: words.invoicePdfActivity,
    reserved: words.invoicePdfReserved,
    page: words.invoicePdfPage,
    titleNumbered: invoice.isCreditNote
        ? words.billCreditNoteCard('{value}')
        : invoice.isDepositInvoice
        ? words.invoicePdfDepositNumber('{value}')
        : invoice.isFinalInvoice
        ? words.invoicePdfFinalNumber('{value}')
        : words.billInvoiceCard('{value}'),
    issuedOnDated: words.invoicePdfIssuedOnDate('{value}'),
    issuedByNamed: words.invoicePdfIssuedByName('{value}'),
    replacesNumbered: words.invoicePdfReplacesNumber('{value}'),
    creditReason: documentReasonLine(reportStringsOf(words, formatLocale: printLocale), invoice),
    vatRated: words.vatPdfVatRate('{value}'),
    formatLocale: printLocale,
    // #4892 — the words the bill and the invoice sheet say it with.
    invoiceTotal: words.billInvoiceTotal,
    paidSoFar: words.billInvoicePaid,
    credited: words.billInvoiceCredited,
    remaining: words.billInvoiceRemaining,
    awaitingVerification: words.invoiceStatusUnverified,
    // The lines' amount column says the line's total, as the shipped bands do.
    lineAmount: words.reportColTotal,
  );
}

/// #837 — every appended invoice keeps its OWN issue date and period;
/// only the stamp is about where it went. [mentionsOf] says the lines required
/// by law of each.
List<InvoiceAnnex> invoiceAnnexesOf(
  Invoice invoice,
  List<Invoice> annexInvoices,
  DateFormat dateFormat, {
  required AppLocalizations l10n,
  required String localeName,
  required List<String> Function(Invoice source) mentionsOf,
}) => [
  for (final source in annexInvoices)
    (
      invoice: source,
      dateLabel: dateFormat.format(source.issuedAt),
      periodLabel: invoicePeriodLabelOf(localeName, source),
      watermark: l10n.invoicePdfSettledIn(invoice.number),
      mentions: mentionsOf(source),
    ),
];

/// #488 — the pictures the report bands name, resolved by the caller.
Future<Map<String, Uint8List>> reportImagesOf(
  InvoiceReport? report,
  Future<Uint8List?> Function(String name)? reportImage,
) async {
  final reportImages = <String, Uint8List>{};
  if (report != null && reportImage != null) {
    for (final name in reportImageRefs(report)) {
      final imageBytes = await reportImage(name);
      if (imageBytes != null) reportImages[name] = imageBytes;
    }
  }
  return reportImages;
}
