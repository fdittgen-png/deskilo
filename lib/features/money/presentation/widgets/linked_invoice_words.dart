// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the pages name an invoice of a linked business, and why it was not taken over.
import '../../../../core/failure/problem_report.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/linked_invoice_take_over.dart';
import '../../domain/einvoice_inbox.dart';

/// The title of the page of [entry]: what it is, its number and its seller.
String linkedInvoiceTitle(AppLocalizations l10n, LinkedInvoiceEntry entry) => entry.document.isCreditNote
    ? l10n.linkedInvoiceCreditTitle(entry.document.number, entry.seller)
    : l10n.linkedInvoiceTitle(entry.document.number, entry.seller);

/// Where [document] came from: a linked business, a file, or both; null where the server does not say.
String? inboxOriginText(AppLocalizations l10n, InboxDocument document) => switch ((
  document.origins.contains(InboxOrigin.linked),
  document.origins.contains(InboxOrigin.file),
)) {
  (true, true) => l10n.eInvoiceOriginBoth,
  (true, false) => l10n.eInvoiceOriginLinked,
  (false, true) => l10n.eInvoiceOriginFile,
  (false, false) => null,
};

/// What differs from the earlier invoice that [as] names, in one sentence: "Same number as the invoice of ..., but due on ...".
/// [day] writes a day as the page does. Null where nothing this version knows differs.
String? sameNumberText(AppLocalizations l10n, SameNumberAs as, String? due, String Function(String isoDay) day) {
  final said = [
    if (as.differs.contains('due_date'))
      if (due == null || as.dueDate == null)
        l10n.eInvoiceDiffersDueOther
      else
        l10n.eInvoiceDiffersDue(day(due), day(as.dueDate!)),
    if (as.differs.contains('lines')) l10n.eInvoiceDiffersLines,
    if (as.differs.contains('pay_to')) l10n.eInvoiceDiffersPayTo,
  ];
  return said.isEmpty ? null : l10n.eInvoiceSameNumberBut(day(as.issueDate), said.join(', '));
}

/// What is to be looked at for [reason], in one sentence; a reason of a newer server is named in general.
String inboxCheckText(AppLocalizations l10n, InboxCheck reason) => switch (reason) {
  InboxCheck.sameNumber => l10n.eInvoiceCheckSameNumber,
  InboxCheck.taxNumber => l10n.eInvoiceCheckTaxNumber,
  InboxCheck.payTo => l10n.eInvoiceCheckPayTo,
  InboxCheck.unknown => l10n.eInvoiceCheckOther,
};

/// Why the server did not take the invoice over, in words for the person who pressed.
String linkedInvoiceRefusal(AppLocalizations l10n, Object error) => switch (takeOverRefusalOf(error)) {
  TakeOverRefusal.gone => l10n.linkedInvoiceRefusedGone,
  TakeOverRefusal.purchasesOff => l10n.linkedInvoiceRefusedPurchasesOff,
  TakeOverRefusal.requestUsed => l10n.linkedInvoiceRefusedBusy,
  TakeOverRefusal.otherSupplier => l10n.linkedInvoiceRefusedSupplier,
  TakeOverRefusal.decided => l10n.linkedInvoiceRefusedDecided,
  TakeOverRefusal.recorded => l10n.linkedInvoiceRefusedRecorded,
  null => causeUnknown(l10n, l10n.linkedInvoiceNotTaken),
};
