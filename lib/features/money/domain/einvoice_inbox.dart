// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'einvoice_delivery.dart';
import 'einvoice_original.dart';
import 'inbound_einvoice.dart';

export 'einvoice_delivery.dart';
export 'einvoice_original.dart';

/// #2358 — where a decision stands.
enum InboxStatus {
  received,
  matched,
  rejected;

  static InboxStatus of(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => received);
}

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
  });

  factory InboxDocument.fromRow(Object? raw) {
    final r = JsonReader.of(raw, context: 'einvoice_inbox');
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

  /// A credit note (UNTDID 381 or 384), not an invoice.
  bool get isCreditNote => documentType == '381' || documentType == '384';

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
abstract interface class EInvoiceInboxRepository implements EInvoiceDeliveryRepository, EInvoiceOriginalsRepository {
  Future<List<InboxDocument>> fetchInbox(String workspaceId);

  /// Stores [xml] with what the parser read; throws when the server
  /// refuses (a duplicate, a total that does not add up, no permission).
  Future<void> ingest(String workspaceId, String xml, InboundEInvoice parsed);

  Future<List<InboxCandidate>> candidates(String documentId);

  Future<void> match(String documentId, String eventId);

  Future<void> reject(String documentId, String reason);
}
