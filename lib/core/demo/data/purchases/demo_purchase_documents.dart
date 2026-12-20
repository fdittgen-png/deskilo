// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a purchase document's life, by the server's rules: a draft saved under its request id, sent for approval
// (only a draft bill or receipt, at its revision), then approved, standing as a payable to its supplier, or
// rejected; and the documents a scenario hands the space already approved or waiting.
import '../../../codes/dk_code.dart';
import '../purchase_receipt_line.dart';
import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchases_domain.dart';

class DemoPurchaseDocuments {
  DemoPurchaseDocuments(this._b);

  final DemoPurchaseBook _b;

  /// A supplier bill the demo space already approved: it stands as a payable to [supplierId], with the payments
  /// reported against it so far.
  void addApproved(
    PurchaseDetail bill,
    String supplierId,
    List<SettlementAllocation> payments,
  ) {
    final approved = demoInState(bill, PurchaseState.approved);
    _b.held.add(approved);
    _b.payables.insert(
      0,
      demoSupplierPayable(
        approved,
        supplierId,
        currency: bill.summary.currency,
        payments: payments,
      ),
    );
  }

  /// The draft [draft] saved under [requestId]: its id, the detail saved (null: a replay) and whether it is new.
  ({String id, PurchaseDetail? saved, bool added}) save(
    String requestId,
    PurchaseDraft draft,
  ) {
    if (_b.requests[requestId] case final replay?) {
      return (id: replay, saved: null, added: false);
    }
    final id = draft.purchaseId ?? 'demo-purchase-${_b.held.length + 1}';
    final detail = switch (draft) {
      // Only the category changes: the draft keeps everything else, as the server's save of the whole draft does.
      PurchaseBillCategoryChange() => demoRefiled(_heldDraft(draft), draft.categoryId),
      _ => demoDraftDetail(id, draft),
    };
    _refuseTakenReference(detail);
    final i = _b.doc(id);
    if (i < 0) {
      _b.held.add(detail);
    } else {
      _b.held[i] = detail;
    }
    _b.requests[requestId] = id;
    return (id: id, saved: detail, added: i < 0);
  }

  /// The held draft [change] names, refused as the server refuses an edit: an unknown document, one that is no
  /// longer a draft, or one saved since [change] was read (a stale revision).
  PurchaseDetail _heldDraft(PurchaseBillCategoryChange change) {
    final i = _b.doc(change.purchaseId!);
    if (i < 0) throw StateError('unknown purchase');
    final held = _b.held[i];
    if (held.summary.state != PurchaseState.draft) throw StateError('only a draft can be edited');
    if (held.revision != change.expectedRevision) throw StateError('stale revision');
    return held;
  }

  /// #4968 -- a bill's reference is held once per supplier, whatever the other
  /// bill's state (DKX09).
  void _refuseTakenReference(PurchaseDetail d) {
    final key = supplierReferenceKey(d.summary.reference);
    if (d.summary.kind != PurchaseKind.bill || d.summary.supplierId == null || key == null) return;
    final taken = _b.held.any(
      (o) =>
          o.summary.id != d.summary.id &&
          o.summary.kind == PurchaseKind.bill &&
          o.summary.supplierId == d.summary.supplierId &&
          supplierReferenceKey(o.summary.reference) == key,
    );
    if (taken) {
      throw demoRefused(DkCode.dkx09, 'this supplier invoice reference is already recorded for this supplier');
    }
  }

  /// Sends the draft [purchaseId] for approval: the kind it is, or null when [requestId] already did.
  PurchaseKind? submit(String purchaseId, int revision, String requestId) {
    // The same request answers what it answered (a lost reply retried).
    if (_b.requests[requestId] == purchaseId) return null;
    final i = _b.doc(purchaseId);
    if (i < 0) throw StateError('unknown purchase');
    final d = _b.held[i];
    if (d.summary.kind == PurchaseKind.creditNote ||
        d.summary.state != PurchaseState.draft ||
        d.revision != revision) {
      throw StateError('only a draft bill or receipt can be submitted');
    }
    _b.held[i] = demoInState(d, PurchaseState.pending);
    _b.requests[requestId] = purchaseId;
    return d.summary.kind;
  }

  PurchaseState decide(
    String purchaseId,
    int revision, {
    required bool approve,
  }) {
    final i = _b.doc(purchaseId);
    if (i < 0) throw StateError('unknown purchase');
    final d = _b.held[i];
    if (d.summary.state != PurchaseState.pending || d.revision != revision) {
      throw StateError('only a purchase awaiting approval is decided');
    }
    final state = approve ? PurchaseState.approved : PurchaseState.rejected;
    _b.held[i] = demoInState(d, state);
    if (approve) {
      _b.payables.insert(
        0,
        demoSupplierPayable(
          _b.held[i],
          d.summary.supplierId ?? 'supplier-of-$purchaseId',
          currency: d.summary.currency.isEmpty
              ? _b.functionalCurrency
              : d.summary.currency,
        ),
      );
    }
    return state;
  }
}
