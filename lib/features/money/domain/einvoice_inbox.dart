// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'einvoice_delivery.dart';
import 'einvoice_original.dart';
import 'inbound_einvoice.dart';
import 'linked_invoice.dart';

export 'einvoice_delivery.dart';
export 'einvoice_original.dart';
export 'linked_invoice.dart';
export 'purchase_draft.dart' show PurchaseDraft;

/// #2358 — where a decision stands.
enum InboxStatus {
  received,
  matched,
  rejected;

  static InboxStatus of(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => received);
}

/// How an invoice came into the inbox. One entry can have come both ways.
enum InboxOrigin {
  /// A linked business sent it when it issued it.
  linked,

  /// Somebody added its file, or the platform handed it over.
  file,
}

/// What a person should look at before an invoice of the inbox is taken over.
enum InboxCheck {
  /// Another entry has this number.
  sameNumber('same_number'),

  /// Its tax number is not the one of the supplier's record.
  taxNumber('tax_number'),

  /// It came twice, with different accounts to pay to.
  payTo('pay_to'),

  /// A reason this version of the app does not know.
  unknown('');

  const InboxCheck(this.wire);

  /// The server's word for it.
  final String wire;

  /// Reads the server's word.
  static InboxCheck of(String word) => values.firstWhere((v) => v.wire == word, orElse: () => unknown);
}

/// The earlier invoice with the same number, date and totals an entry is not a copy of: its days, as `yyyy-mm-dd`, and what
/// differs from it (`due_date`, `lines`, `pay_to`).
typedef SameNumberAs = ({String issueDate, String? dueDate, Set<String> differs});

/// Reads `same_number_as` of the row [r]; null where nothing is named.
SameNumberAs? _sameNumberOf(JsonReader r) => switch (r.objectOrNull('same_number_as')) {
  final other? => (
    issueDate: other.stringOr('issue_date'),
    dueDate: other.stringOrNull('due_date'),
    differs: other.strings('differs').toSet(),
  ),
  null => null,
};

/// Whether [documentType] is a credit note's (UNTDID 381 or 384), not an invoice's.
bool isCreditNoteType(String documentType) => documentType == '381' || documentType == '384';

/// One supplier invoice in the inbox (`einvoice_inbox`, 0415), without the
/// XML — the bytes stay on the server.
class InboxDocument {
  const InboxDocument({
    required this.id,
    required this.number,
    required this.issueDate,
    required this.currency,
    required this.supplierName,
    required this.grossCents,
    required this.status,
    this.documentType = '380',
    this.rejectReason = '',
    this.supplierId,
    this.supplierNumber = '',
    this.netCents,
    this.taxCents,
    this.dueDate,
    this.purchaseId,
    this.isDelivered = false,
    this.isFile = true,
    this.checkReasons = const [],
    this.origins = const {InboxOrigin.file},
    this.sameNumberAs,
  });

  /// Reads a row of the inbox. A server without the linked channel gives neither its origin nor what is to be checked.
  factory InboxDocument.fromRow(Object? raw) {
    final r = JsonReader.of(raw, context: 'einvoice_inbox');
    final origin = r.stringOrNull('origin');
    final delivered = origin == 'linked' || r.stringOrNull('source_invoice_id') != null;
    // the list reads the syntax of the file, the page is told that there is one
    final hasFile = origin == 'file' || r.stringOrNull('syntax') != null || r.boolOr('has_file', fallback: false);
    return InboxDocument(
      id: r.string('id'),
      number: r.stringOr('invoice_number'),
      issueDate: r.stringOr('issue_date'),
      currency: r.stringOr('currency'),
      supplierName: r.stringOr('supplier_name'),
      grossCents: r.intOrNull('gross_cents') ?? 0,
      status: InboxStatus.of(r.stringOrNull('status')),
      documentType: r.stringOr('document_type', '380'),
      rejectReason: r.stringOr('reject_reason'),
      supplierId: r.stringOrNull('supplier_id'),
      supplierNumber:
          r.objectOrNull('suppliers')?.stringOr('supplier_number') ?? '',
      netCents: r.intOrNull('net_cents'),
      taxCents: r.intOrNull('tax_cents'),
      dueDate: r.stringOrNull('due_date'),
      isDelivered: delivered,
      isFile: origin != 'linked',
      checkReasons: [for (final word in r.strings('check_reasons')) InboxCheck.of(word)],
      sameNumberAs: _sameNumberOf(r),
      origins: origin == null ? const {} : {if (delivered) InboxOrigin.linked, if (hasFile) InboxOrigin.file},
    );
  }

  final String id;
  final String number;
  final String issueDate;
  final String currency;
  final String supplierName;
  final int grossCents;
  final InboxStatus status;
  final String documentType;
  final String rejectReason;

  /// #2567 — the supplier this document was linked to (by its verified tax
  /// identifier, or by a person); null while it waits for a review. The
  /// raw [supplierName] above stays what the document said.
  final String? supplierId;
  final String supplierNumber;

  /// #5207 -- BT-109 and BT-110 as the inbox kept them; null: not read.
  final int? netCents;
  final int? taxCents;

  /// #5207 -- BT-9, as `yyyy-mm-dd`; null when the document names none.
  final String? dueDate;

  /// #5207 -- the purchase this document is the evidence of
  /// (`purchase_sources`); null while it funds none.
  final String? purchaseId;

  /// Whether a linked business sent it, also where the same invoice came as a file.
  final bool isDelivered;

  /// Whether it came as a file first; one that was sent first and got its file later is counted as sent.
  final bool isFile;

  /// What a person should look at before it is taken over; it blocks nothing.
  final List<InboxCheck> checkReasons;

  /// What it has the number, date and totals of without being the same; null where there is none.
  final SameNumberAs? sameNumberAs;

  /// Where it came from, both ways where it came both ways; empty where the server does not say.
  final Set<InboxOrigin> origins;

  /// A credit note (UNTDID 381 or 384), not an invoice.
  bool get isCreditNote => isCreditNoteType(documentType);

  /// This document with what changed; every other fact kept.
  InboxDocument copyWith({
    String? purchaseId,
    InboxStatus? status,
    String? rejectReason,
  }) => InboxDocument(
    id: id,
    number: number,
    issueDate: issueDate,
    currency: currency,
    supplierName: supplierName,
    grossCents: grossCents,
    status: status ?? this.status,
    documentType: documentType,
    rejectReason: rejectReason ?? this.rejectReason,
    supplierId: supplierId,
    supplierNumber: supplierNumber,
    netCents: netCents,
    taxCents: taxCents,
    dueDate: dueDate,
    purchaseId: purchaseId ?? this.purchaseId,
    isDelivered: isDelivered,
    isFile: isFile,
    checkReasons: checkReasons,
    origins: origins,
    sameNumberAs: sameNumberAs,
  );
}

/// A filed expense a document may be the invoice of.
class InboxCandidate {
  const InboxCandidate({
    required this.eventId,
    required this.filedOn,
    required this.category,
    required this.note,
    required this.amountCents,
  });

  factory InboxCandidate.fromRow(Object? raw) {
    final r = JsonReader.of(raw, context: 'einvoice_match_candidates');
    return InboxCandidate(
      eventId: r.string('event_id'),
      filedOn: r.stringOr('filed_on'),
      category: r.stringOr('category'),
      note: r.stringOr('note'),
      amountCents: r.intOrNull('amount_cents') ?? 0,
    );
  }

  final String eventId;
  final String filedOn;
  final String category;
  final String note;
  final int amountCents;
}

/// The inbox of a business: its documents, the decisions on them, what the platform handed over for it, and the originals.
abstract interface class EInvoiceInboxRepository
    implements EInvoiceDeliveryRepository, EInvoiceOriginalsRepository, LinkedInvoiceInbox {
  Future<List<InboxDocument>> fetchInbox(String workspaceId);

  /// Stores [xml] with what the parser read; throws when the server
  /// refuses (a duplicate, a total that does not add up, no permission).
  Future<void> ingest(String workspaceId, String xml, InboundEInvoice parsed);

  Future<List<InboxCandidate>> candidates(String documentId);

  Future<void> match(String documentId, String eventId);

  Future<void> reject(String documentId, String reason);
}
