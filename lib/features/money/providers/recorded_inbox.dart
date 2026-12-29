// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The received invoices as the pages show them while the app is being filmed. A sender that is one of the suppliers has
// the invented name of the supplier's own page. Nothing made here is saved: a purchase drafted from an invoice takes
// the invoice as the server sent it.
import '../../../core/privacy/recording_privacy.dart';
import '../domain/einvoice_inbox.dart';
import 'recorded_bank_lines.dart';

/// [document] with its sender invented, its own number and the reason it was refused for as references; days, amounts
/// and the number the supplier has here stay. [keys] is supplier id → key, [parties] the key by the supplier's name.
InboxDocument recordingInboxDocument(InboxDocument document, Map<String, String> keys, Map<String, String> parties) {
  final key = switch (document.supplierId) {
    final supplier? => keys[supplier] ?? supplier,
    // not linked yet: the name the document writes says whose it is
    null => recordingPartyKey(parties, document.supplierName),
  };
  return InboxDocument(
    id: document.id,
    number: recordingReference(document.number),
    issueDate: document.issueDate,
    currency: document.currency,
    supplierName: recordingName(key, document.supplierName),
    grossCents: document.grossCents,
    status: document.status,
    documentType: document.documentType,
    rejectReason: recordingReference(document.rejectReason),
    supplierId: document.supplierId,
    supplierNumber: document.supplierNumber,
    netCents: document.netCents,
    taxCents: document.taxCents,
    dueDate: document.dueDate,
    purchaseId: document.purchaseId,
    isDelivered: document.isDelivered,
    isFile: document.isFile,
    checkReasons: document.checkReasons,
    origins: document.origins,
    sameNumberAs: document.sameNumberAs,
  );
}

/// [entry] with its seller, its accounts and the numbers it names invented; the words of its lines, its days and its amounts stay. What is
/// saved is made of the entry as the server sent it.
LinkedInvoiceEntry recordingLinkedInvoice(LinkedInvoiceEntry entry, Map<String, String> keys, Map<String, String> parties) {
  LinkedRecord? named(LinkedRecord? r) => r == null ? null : (id: r.id, number: recordingReference(r.number), state: r.state);
  final document = recordingInboxDocument(entry.document, keys, parties);
  // the first account is the one the supplier's own page invents
  final key = keys[document.supplierId] ?? document.supplierId ?? document.supplierName;
  return LinkedInvoiceEntry(
    document: document,
    lines: entry.lines,
    supplierName: entry.supplierName.isEmpty ? '' : document.supplierName,
    orderReference: recordingReference(entry.orderReference),
    order: named(entry.order),
    creditedNumber: recordingReference(entry.creditedNumber),
    creditedPurchase: named(entry.creditedPurchase),
    purchase: entry.purchase,
    account: entry.account,
    accounts: [
      for (final (i, a) in entry.accounts.indexed)
        (account: recordingAccount(i == 0 ? key : '$key $i', a.account), bankCode: a.bankCode.isEmpty ? '' : recordingReference(a.bankCode)),
    ],
  );
}

/// The filed expense [candidate] with its note, which may name somebody, as a reference.
InboxCandidate recordingInboxCandidate(InboxCandidate candidate) => InboxCandidate(
  eventId: candidate.eventId,
  filedOn: candidate.filedOn,
  category: candidate.category,
  note: recordingReference(candidate.note),
  amountCents: candidate.amountCents,
);
