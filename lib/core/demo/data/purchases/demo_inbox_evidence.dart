// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5207 -- the Demo links a received supplier invoice to a purchase as its
// evidence, as `link_purchase_source_v1` does: one invoice funds one
// purchase, and the same link asked again changes nothing.
import 'demo_purchase_book.dart';
import 'demo_purchases_domain.dart';

mixin DemoInboxEvidence on DemoPurchaseBook implements PurchaseRepository {
  /// The purchase each received invoice is the evidence of.
  final Map<String, String> inboxEvidence = {};

  /// The demonstration files no expense request as a document (#2573); a
  /// received invoice answers the purchase it funds.
  @override
  Future<String?> purchaseFiledFrom(
    String workspaceId, {
    required String sourceKind,
    required String sourceId,
  }) async => sourceKind == 'inbox' ? inboxEvidence[sourceId] : null;

  @override
  Future<void> linkInboxDocument(
    String workspaceId,
    String purchaseId, {
    required int revision,
    required String documentId,
    required String requestId,
  }) async {
    final i = doc(purchaseId);
    if (i < 0) throw StateError('unknown purchase');
    final d = held[i];
    if (d.revision != revision) throw StateError('stale revision');
    final funds = inboxEvidence[documentId];
    if (funds == purchaseId) return;
    if (funds != null) {
      throw StateError('that invoice is already linked to another purchase');
    }
    inboxEvidence[documentId] = purchaseId;
    held[i] = PurchaseDetail(
      summary: d.summary,
      revision: d.revision,
      lines: d.lines,
      sources: [
        ...d.sources,
        PurchaseSource(kind: 'inbox', id: documentId, role: 'evidence'),
      ],
      obligations: d.obligations,
      supplierName: d.supplierName,
      supplierNumber: d.supplierNumber,
      dueOn: d.dueOn,
    );
  }
}
