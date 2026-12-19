// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../features/money/domain/einvoice_inbox.dart';
import '../../../features/money/domain/inbound_einvoice.dart';

/// #2358 — the supplier inbox in memory: a received document waits, a
/// decision is remembered. Demo has no filed expenses to match, so it
/// offers no candidate.
class FakeEInvoiceInboxRepository implements EInvoiceInboxRepository {
  final List<InboxDocument> documents = [];

  /// #5207 -- the purchase a document is the evidence of; the Demo's
  /// purchases answer it (null: none is linked).
  String? Function(String documentId) evidenceOf = (_) => null;

  @override
  Future<List<InboxDocument>> fetchInbox(String workspaceId) async => [
    for (final d in documents)
      switch (evidenceOf(d.id)) {
        final purchase? => d.copyWith(purchaseId: purchase),
        null => d,
      },
  ];

  @override
  Future<void> ingest(
    String workspaceId,
    String xml,
    InboundEInvoice parsed,
  ) async {
    documents.insert(
      0,
      InboxDocument(
        id: 'demo-inbox-${documents.length + 1}',
        number: parsed.number,
        issueDate: parsed.issueDate,
        currency: parsed.currency,
        supplierName: parsed.supplierName,
        grossCents: parsed.grossCents,
        status: InboxStatus.received,
        documentType: parsed.documentType,
        netCents: parsed.netCents,
        taxCents: parsed.taxCents,
        dueDate: parsed.dueDate,
      ),
    );
  }

  @override
  Future<List<InboxCandidate>> candidates(String documentId) async => const [];

  @override
  Future<void> match(String documentId, String eventId) async {}

  @override
  Future<void> reject(String documentId, String reason) async {
    final i = documents.indexWhere((d) => d.id == documentId);
    if (i < 0) return;
    documents[i] = documents[i].copyWith(
      status: InboxStatus.rejected,
      rejectReason: reason,
    );
  }
}
