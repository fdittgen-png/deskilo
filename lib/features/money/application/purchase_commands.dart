// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one door for capturing a supplier bill or a member's receipt. The
// server derives the actor, the state and the totals and decides who may
// (managePurchases for a bill, purchases on); this refuses only what cannot
// be a document at all.
import '../domain/purchase.dart';

class PurchaseCommands {
  const PurchaseCommands(this._repository);

  final PurchaseRepository _repository;

  /// Saves [draft] as a draft bill under [requestId] (the same id retries
  /// the same save). Null, nothing sent, when the amount is not positive or
  /// the stated tax exceeds the gross.
  Future<String?> saveBill(
    String workspaceId,
    String requestId,
    PurchaseBillDraft draft,
  ) async {
    if (draft.grossCents <= 0) return null;
    if (draft.lines.any((l) => l.taxCents != null && (l.taxCents! < 0 || l.taxCents! > l.grossCents))) return null;
    return _repository.saveDraft(workspaceId, requestId, draft);
  }

  /// Saves [draft], a credit note of a supplier for its bill, as a draft under [requestId] (the same id retries the same
  /// save). Null, nothing sent, when it takes nothing back.
  Future<String?> saveCreditNote(String workspaceId, String requestId, SupplierCreditNoteDraft draft) async =>
      draft.grossCents <= 0 ? null : _repository.saveDraft(workspaceId, requestId, draft);

  /// Applies the credit note [noteId] just saved by [saveCreditNote] to its bill under [requestId] (the same id retries the
  /// same step). A refusal propagates.
  Future<PurchaseState> applySavedCreditNote(String workspaceId, String noteId, String requestId) =>
      // a draft that was only saved once is at its first revision
      _repository.applyCreditNote(workspaceId, noteId, 1, requestId);

  /// Files the draft bill [change] names under its new category, and changes nothing else, under [requestId] (the same
  /// id retries the same change). Returns the bill's next revision and category; null, nothing sent, for a document
  /// that is not a draft bill. A refusal (a stale revision, a category the business does not offer, no right)
  /// propagates.
  Future<PurchaseCategorySet?> changeBillCategory(
    String workspaceId,
    String requestId,
    PurchaseBillCategoryChange change,
  ) async {
    if (!mayChangeBillCategory(change.detail)) return null;
    return _repository.setBillCategory(workspaceId, requestId, change);
  }

  /// Records [entry] as the exchange rate of [purchase], a document in
  /// another currency than the space's, or corrects it while the purchase
  /// awaits its approval. Null, nothing sent, for a document in the space's
  /// own currency ([spaceCurrency]). A refusal (an approved purchase whose
  /// rate is recorded, an unknown source, no right) propagates.
  Future<DocumentExchangeRate?> recordExchangeRate(
    String workspaceId,
    PurchaseSummary purchase,
    ExchangeRateEntry entry, {
    required String spaceCurrency,
  }) async {
    if (purchase.currency.isEmpty || purchase.currency == spaceCurrency) {
      return null;
    }
    return _repository.recordExchangeRate(workspaceId, purchase.id, entry);
  }

  /// #2573 — saves a member's receipt of several lines as a draft under
  /// [requestId] (the same id retries the same save). Null, nothing sent,
  /// without a category, a line, or a positive amount on every line.
  Future<String?> saveReceipt(
    String workspaceId,
    String requestId,
    PurchaseReceiptDraft draft,
  ) async {
    if (draft.category.trim().isEmpty ||
        draft.lines.isEmpty ||
        draft.lines.any((l) => l.grossCents <= 0)) {
      return null;
    }
    return _repository.saveDraft(workspaceId, requestId, draft);
  }

  /// #2573 — sends a saved receipt at [revision] to the expense validation:
  /// it files ONE expense of the whole amount. A refusal (a line without
  /// its tax, an unqualified share, a stale revision) propagates.
  Future<PurchaseState> submitReceipt(
    String workspaceId,
    String purchaseId,
    int revision,
    String requestId,
  ) => _repository.submitBill(workspaceId, purchaseId, revision, requestId);

  /// #2573 — links the received invoice [documentId] to [purchase] as its
  /// evidence. A refusal (stale revision, a rejected invoice, no right)
  /// propagates.
  Future<void> linkInboxDocument(
    String workspaceId,
    PurchaseDetail purchase,
    String documentId,
    String requestId,
  ) => _repository.linkInboxDocument(
    workspaceId,
    purchase.summary.id,
    revision: purchase.revision,
    documentId: documentId,
    requestId: requestId,
  );

  /// Records cash paid against [claim]. Null, nothing sent, when the amount
  /// is not positive or exceeds what remains; the server decides the rest
  /// (permission, revision, an invoice that applied the claim).
  Future<PurchaseObligation?> reimburse(
    String workspaceId,
    PurchaseObligation claim,
    ReimbursementCommand command,
  ) async {
    if (!claim.payable ||
        command.amountCents <= 0 ||
        command.amountCents > claim.remainingCents) {
      return null;
    }
    return _repository.recordReimbursement(workspaceId, command);
  }

  /// Settles [amountCents] of [claim] with [credit], which its supplier owes. Null, nothing sent, when the bill is not to be
  /// paid, the credit is not its supplier's in its currency, or the amount is more than either has left. A refusal propagates.
  Future<PurchaseObligation?> useCredit(
    String workspaceId,
    PurchaseObligation claim,
    SupplierCredit credit, {
    required int amountCents,
    required String requestId,
  }) async {
    final fits = usableSupplierCredits([credit], supplierId: claim.creditorId, currency: claim.currency).isNotEmpty;
    if (!claim.payable || !fits || amountCents <= 0 || amountCents > claim.remainingCents || amountCents > credit.leftCents) {
      return null;
    }
    return _repository.useSupplierCredit(
      workspaceId,
      SupplierCreditCommand(
        creditId: credit.creditId!,
        obligationId: claim.id,
        revision: claim.revision,
        amountCents: amountCents,
        requestId: requestId,
      ),
    );
  }

  /// Reverses one recorded payment of [claim] for [reason].
  Future<PurchaseObligation?> reverse(
    String workspaceId,
    PurchaseObligation claim,
    SettlementAllocation payment, {
    required String reason,
    required String requestId,
  }) async {
    if (!payment.reversible || reason.trim().isEmpty) return null;
    return _repository.reverseAllocation(
      workspaceId,
      allocationId: payment.id,
      revision: claim.revision,
      reason: reason.trim(),
      requestId: requestId,
    );
  }

  /// #4968 -- releases [claim], held for a variance, for [reason]; null, nothing sent, when it is not releasable or
  /// the reason is blank.
  Future<PurchaseObligation?> release(
    String workspaceId,
    PurchaseObligation claim, {
    required String reason,
    required String requestId,
  }) async {
    if (!claim.releasable || reason.trim().isEmpty) return null;
    return _repository.releaseHold(
      workspaceId,
      obligationId: claim.id,
      revision: claim.revision,
      reason: reason.trim(),
      requestId: requestId,
    );
  }

  /// Sends a captured bill to approval; null, nothing sent, when it is not a
  /// draft bill.
  Future<PurchaseState?> submit(
    String workspaceId,
    PurchaseDetail bill,
    String requestId,
  ) async {
    final s = bill.summary;
    if (s.kind != PurchaseKind.bill || s.state != PurchaseState.draft) {
      return null;
    }
    return _repository.submitBill(workspaceId, s.id, bill.revision, requestId);
  }

  /// Approves or rejects a bill awaiting approval; a rejection needs its
  /// reason.
  Future<PurchaseState?> decide(
    String workspaceId,
    PurchaseDetail bill, {
    required bool approve,
    required String reason,
    required String requestId,
  }) async {
    if (bill.summary.state != PurchaseState.pending ||
        (!approve && reason.trim().isEmpty)) {
      return null;
    }
    return _repository.decideBill(
      workspaceId,
      bill.summary.id,
      bill.revision,
      approve: approve,
      reason: reason.trim(),
      requestId: requestId,
    );
  }

  /// Applies a drafted credit note to its bill; null, nothing sent, when it
  /// is not a draft credit note.
  Future<PurchaseState?> applyCredit(
    String workspaceId,
    PurchaseDetail credit,
    String requestId,
  ) async {
    final s = credit.summary;
    if (s.kind != PurchaseKind.creditNote || s.state != PurchaseState.draft) {
      return null;
    }
    return _repository.applyCreditNote(
      workspaceId,
      s.id,
      credit.revision,
      requestId,
    );
  }

  /// Takes the applied credit note [credit] back for a [reason] under [requestId] (the same id retries the same step); null,
  /// nothing sent, for any other document. A refusal propagates.
  Future<PurchaseState?> takeBackCredit(String workspaceId, PurchaseDetail credit, {required String reason, required String requestId}) async {
    final s = credit.summary;
    if (s.kind != PurchaseKind.creditNote || s.state != PurchaseState.approved || s.withdrawal != null) return null;
    return _repository.takeBackCreditNote(workspaceId, s.id, credit.revision, reason: reason, requestId: requestId);
  }

  /// Offsets [amountCents] of [claim] against an open invoice of the same
  /// member that still owes at least that much; null, nothing sent, when the
  /// amount cannot be.
  Future<PurchaseObligation?> offset(
    String workspaceId,
    PurchaseObligation claim, {
    required String invoiceId,
    required int invoiceDueCents,
    required int amountCents,
    required String requestId,
  }) async {
    if (!claim.payable ||
        claim.creditorKind != CreditorKind.member ||
        amountCents <= 0 ||
        amountCents > claim.remainingCents ||
        amountCents > invoiceDueCents) {
      return null;
    }
    return _repository.offsetClaim(
      workspaceId,
      ClaimOffset(
        obligationId: claim.id,
        invoiceId: invoiceId,
        amountCents: amountCents,
        revision: claim.revision,
        requestId: requestId,
      ),
    );
  }
}
