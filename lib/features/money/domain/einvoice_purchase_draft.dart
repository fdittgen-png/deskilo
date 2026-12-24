// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5207 -- a supplier invoice the inbox received becomes a purchase draft:
// its supplier, number, dates, currency and one line carrying the net and
// the tax, as the inbox read them. The parser reads no lines, so the
// document's totals are the draft's one line.
import 'einvoice_inbox.dart';
import 'purchase_draft.dart';

/// Why an inbox document does not become a draft.
enum InvoiceDraftRefusal {
  /// A credit note, or a document already matched or rejected.
  notOpen,

  /// No supplier of the space is linked to the document, and none was
  /// chosen.
  supplierUnmapped,

  /// The document is already the evidence of another purchase.
  alreadyLinked,
}

/// Whether [document] may still become a purchase draft: a received
/// invoice that funds no purchase yet.
bool offersPurchaseDraft(InboxDocument document) =>
    document.status == InboxStatus.received &&
    !document.isCreditNote &&
    document.purchaseId == null;

/// The first reason [document] does not become a draft for [supplierId]
/// (null: none was chosen); null when it does. The server checks again.
InvoiceDraftRefusal? invoiceDraftRefusal(
  InboxDocument document, {
  required String? supplierId,
}) {
  if (document.purchaseId != null) return InvoiceDraftRefusal.alreadyLinked;
  if (!offersPurchaseDraft(document)) return InvoiceDraftRefusal.notOpen;
  if (supplierId == null) return InvoiceDraftRefusal.supplierUnmapped;
  return null;
}

/// The draft [document] fills, owed to [supplierId].
PurchaseBillDraft purchaseDraftOf(
  InboxDocument document, {
  required String supplierId,
}) => PurchaseBillDraft.withLines(
  lines: [PurchaseLineDraft(grossCents: document.grossCents, taxCents: document.taxCents)],
  supplierId: supplierId,
  reference: document.number,
  originalDate: DateTime.tryParse(document.issueDate),
  dueOn: switch (document.dueDate) {
    final due? => DateTime.tryParse(due),
    null => null,
  },
  currency: document.currency.isEmpty ? null : document.currency,
);
