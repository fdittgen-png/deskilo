// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines required by law on an invoice sheet without a design. A design has a place for each of them; the plain sheet
// prints them under its totals. Their values are the placeholders the shipped bands print, their captions the bands' own
// words, so the two cannot say different things of one invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/report_data.dart';
import '../domain/report_placeholder.dart';
import 'invoice_pdf_file_options.dart';

/// The lines of [data] (`invoiceReportData`) that the plain sheet of [printed] does not say elsewhere, in the order of
/// the shipped bands and in the words of [l10n]; a line without a value is not there at all.
///
/// The sheet's head already gives the [creditReason] and, for the invoice that goes in the envelope, the seller's
/// registration: neither is said again.
List<String> plainSheetMentions(
  Map<String, Object?> data, {
  required AppLocalizations l10n,
  required Invoice printed,
  required String creditReason,
}) {
  String of(ReportPlaceholder field) => '${data[field.key] ?? ''}'.trim();
  // Under the totals nothing shows whose number a number is, as the two columns of the bands do: the name says it.
  String named(ReportPlaceholder party, String text) =>
      text.isEmpty ? '' : [of(party), text].where((part) => part.isNotEmpty).join(' · ');
  String captioned(String caption, ReportPlaceholder field, [String between = ' ']) =>
      of(field).isEmpty ? '' : '$caption$between${of(field)}';

  final registration = of(ReportPlaceholder.sellerRegistration);
  final special = of(ReportPlaceholder.specialMentions);
  return [
    of(ReportPlaceholder.sellerLegalForm),
    captioned(l10n.invoicePdfDueOn, ReportPlaceholder.dueDate),
    captioned(l10n.invoicePdfPurchaseOrder, ReportPlaceholder.purchaseOrder),
    captioned(l10n.invoicePdfBuyerReference, ReportPlaceholder.buyerReference),
    if (of(ReportPlaceholder.deliveryTerm) case final term when term.isNotEmpty) l10n.handoverTermLine(term),
    if (!printed.workspaceAddress.contains(registration)) named(ReportPlaceholder.workspace, registration),
    named(ReportPlaceholder.workspace, captioned(l10n.legalIdentityVatId, ReportPlaceholder.sellerVatId, ': ')),
    named(ReportPlaceholder.member, of(ReportPlaceholder.clientLegalId)),
    named(ReportPlaceholder.member, captioned(l10n.legalIdentityVatId, ReportPlaceholder.clientVatId, ': ')),
    of(ReportPlaceholder.exemptionReason),
    of(ReportPlaceholder.vatExigibilityMention),
    [
      of(ReportPlaceholder.paymentTerms),
      of(ReportPlaceholder.escompte),
    ].where((part) => part.isNotEmpty).join(' — '),
    of(ReportPlaceholder.latePenalty),
    of(ReportPlaceholder.recoveryIndemnity),
    of(ReportPlaceholder.insurance),
    // the reason of a credit note opens the special mentions
    if (creditReason.isNotEmpty && special.startsWith(creditReason))
      special.substring(creditReason.length).trim()
    else
      special,
  ].where((line) => line.isNotEmpty).toList();
}

/// The lines of [source], an invoice regrouped by [front] and printed behind it: from its own frozen facts and the day
/// it was due itself. The conditions of the customer in [options] are those of the customer of [front] alone.
List<String> annexMentions(
  Invoice source, {
  required Invoice front,
  required InvoicePdfFileOptions options,
  required ReportStrings said,
  required AppLocalizations l10n,
  required String creditReason,
}) {
  final sameCustomer = source.memberId == front.memberId;
  return plainSheetMentions(
    invoiceReportData(
      said,
      source,
      proforma: false,
      copy: false,
      workspace: options.workspace,
      memberTerms: sameCustomer ? options.memberTerms : null,
      memberCapacity: sameCustomer ? options.memberCapacity : null,
      dueAt: source.dueOn,
      reference: options.reference,
    ),
    l10n: l10n,
    printed: source,
    creditReason: creditReason,
  );
}
