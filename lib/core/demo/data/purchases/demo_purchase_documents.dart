// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a purchase document's life, by the server's rules: a draft saved under its request id, sent for approval
// (only a draft bill or receipt, at its revision), then approved, standing as a payable to its supplier, or
// rejected; and the documents a scenario hands the space already approved or waiting.
import '../../../codes/dk_code.dart';
import '../book_profile_repository.dart' show demoDayOf;
import '../purchase_receipt_line.dart';
import 'demo_credit_note_links.dart';
import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchases_domain.dart';

/// The life of the Demo's purchase documents (save, category change, submit, decide), kept by the rules the server
/// applies; used by `FakePurchaseRepository`, which holds one over its book.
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

  /// The draft [draft] saved under [requestId]: its id, the detail saved (null: a replay) and whether it is new. The
  /// caller has already refused a supplier bill from an actor without the right (`demoRefuseDraftKind`). A
  /// draft naming a document is first refused as the server refuses an edit (`demoRefuseDraftEdit`: an unknown
  /// purchase, another member's receipt, a supplier bill when the actor [mayCapture] none, a change of kind, a
  /// document no longer a draft, a stale revision); a new draft sent with a revision is refused as stale
  /// (`demoRefuseNewDraft`). Its category, a bill's by id and a member receipt's text read as a code, is then one of
  /// the [offered] categories and active, or the one the draft already holds (DKX01); the draft keeps the id it
  /// resolved to and the server's text.
  ({String id, PurchaseDetail? saved, bool added}) save(
    String requestId,
    PurchaseDraft draft, {
    List<DemoCategory>? offered,
    bool mayCapture = true,
  }) {
    if (_b.requests[requestId] case final replay?) {
      return (id: replay, saved: null, added: false);
    }
    final id = draft.purchaseId ?? 'demo-purchase-${_b.held.length + 1}';
    final at = _b.doc(id);
    if (draft.purchaseId != null) {
      demoRefuseDraftEdit(
        _b.held,
        at,
        draft,
        submitter: _b.receiptSubmitter[id],
        actor: _b.actor(),
        mayCapture: mayCapture,
      );
    } else {
      demoRefuseNewDraft(draft);
    }
    final corrects = demoCorrectedBill(_b, draft);
    // a new draft holds nothing yet, so a retired category is refused on it: only a draft filed before keeps one
    final held = at < 0 ? null : _b.held[at].summary.categoryId;
    final resolved = switch (draft) {
      PurchaseBillDraft(:final categoryId) ||
      SupplierCreditNoteDraft(:final categoryId) => demoResolveCategory(offered, id: categoryId, held: held),
      PurchaseReceiptDraft(:final category) => demoResolveCategory(offered, text: category, held: held),
      _ => null,
    };
    // a bill and a receipt alike keep the text the server writes beside the id, which the vendor figures group by
    final filedUnder = resolved == null ? null : (id: resolved.id, filed: resolved.filed);
    final before = at < 0 ? null : _b.held[at];
    final detail = demoDraftDetail(
      id,
      draft,
      spaceCurrency: _b.functionalCurrency,
      nameOf: _b.supplierName,
      filedUnder: filedUnder,
      held: before,
      corrects: corrects,
    );
    _refuseTakenReference(detail);
    if (at < 0) {
      _b.held.add(detail);
      if (draft is PurchaseReceiptDraft) _b.receiptSubmitter[id] = _b.actor();
    } else {
      _b.held[at] = detail;
    }
    _b.requests[requestId] = id;
    return (id: id, saved: detail, added: at < 0);
  }

  /// The answer each category change gave, by request id: a lost reply retried answers the same, as the server's
  /// request log does.
  final _categorySets = <String, PurchaseCategorySet>{};

  /// Files the draft bill [change] names under its category, with that category's text beside the id, and keeps
  /// everything else, as `set_purchase_category_v1` does; returns its next revision and category. Refused as the server refuses it: an unknown document or one that
  /// is not a bill (DKN01), one no longer a draft (DKD01), one saved since [change] was read (DK409), or a category
  /// not among the [offered] ones and active, other than the one the draft already holds (DKX01).
  PurchaseCategorySet setCategory(
    String requestId,
    PurchaseBillCategoryChange change, {
    List<DemoCategory>? offered,
  }) {
    if (_categorySets[requestId] case final replay?) return replay;
    final i = _b.doc(change.purchaseId);
    // an unknown id answers as a receipt does: not a bill this command changes (DKN01)
    if (i < 0 || _b.held[i].summary.kind != PurchaseKind.bill) {
      throw demoRefused(DkCode.dkn01, 'only a supplier bill of this space changes its category here');
    }
    final held = _b.held[i];
    if (held.summary.state != PurchaseState.draft) throw demoRefused(DkCode.dkd01, 'only a draft can be edited');
    if (held.revision != change.expectedRevision) throw demoRefused(DkCode.dk409, 'stale revision');
    // checked last, as the server does: a stale or posted bill answers its own refusal before its category is read
    final resolved = demoResolveCategory(offered, id: change.categoryId, held: held.summary.categoryId);
    final refiled = demoRefiled(held, change.categoryId, text: resolved?.filed ?? '');
    _b.held[i] = refiled;
    return _categorySets[requestId] = (revision: refiled.revision, categoryId: refiled.summary.categoryId);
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
    if (d.summary.kind == PurchaseKind.bill) {
      if (d.summary.originalDate == null) {
        throw demoFieldRefused('original_date', 'missing', 'a bill needs its date');
      }
      demoRefuseTaxOffRate(d);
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
      _b.approvedOn[purchaseId] = demoDayOf(_b.clock());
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
