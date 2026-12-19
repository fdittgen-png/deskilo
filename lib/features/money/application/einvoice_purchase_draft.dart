// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5207 -- "Create the purchase from this invoice": the draft is saved
// through `save_purchase_draft_v1`, then the document is linked to it as its
// evidence through `link_purchase_source_v1`. Both commands replay a
// request id, so a retry after a lost answer saves once and links once.
import '../../../core/ids/request_id.dart';
import '../domain/einvoice_inbox.dart';
import '../domain/einvoice_purchase_draft.dart';
import '../domain/purchase.dart';

/// One person's intent to turn one document into a draft: the ids its
/// two commands are sent under, and the purchase once it was saved.
class InvoiceDraftAttempt {
  InvoiceDraftAttempt()
    : saveRequestId = newRequestId(),
      linkRequestId = newRequestId();

  final String saveRequestId;
  final String linkRequestId;

  /// The draft this attempt saved; null before the server answered.
  String? purchaseId;
}

/// What became of an attempt: the draft, or why there is none.
typedef InvoiceDraftResult = ({
  String? purchaseId,
  InvoiceDraftRefusal? refusal,
});

class EInvoicePurchaseDrafts {
  const EInvoicePurchaseDrafts(this._purchases);

  final PurchaseRepository _purchases;

  /// Saves the draft [document] fills for [supplierId] and links the
  /// document to it. A refusal is answered before anything is sent; what
  /// the server refuses (no right, purchases off) is thrown.
  Future<InvoiceDraftResult> create(
    String workspaceId,
    InboxDocument document, {
    required String? supplierId,
    required InvoiceDraftAttempt attempt,
  }) async {
    final refusal = invoiceDraftRefusal(document, supplierId: supplierId);
    if (refusal != null) return (purchaseId: null, refusal: refusal);
    // The inbox read may be old: the evidence is read again first.
    final filed = await _purchases.purchaseFiledFrom(
      workspaceId,
      sourceKind: 'inbox',
      sourceId: document.id,
    );
    if (filed != null) {
      return filed == attempt.purchaseId
          ? (purchaseId: filed, refusal: null)
          : (purchaseId: null, refusal: InvoiceDraftRefusal.alreadyLinked);
    }
    final id = await _purchases.saveDraft(
      workspaceId,
      attempt.saveRequestId,
      purchaseDraftOf(document, supplierId: supplierId!),
    );
    attempt.purchaseId = id;
    final saved = await _purchases.fetchDetail(workspaceId, id);
    await _purchases.linkInboxDocument(
      workspaceId,
      id,
      revision: saved.revision,
      documentId: document.id,
      requestId: attempt.linkRequestId,
    );
    return (purchaseId: id, refusal: null);
  }
}
