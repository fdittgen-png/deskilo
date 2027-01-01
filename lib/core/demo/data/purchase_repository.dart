// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async' show FutureOr;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show FxRate;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../time/calendar_days.dart';
import 'purchase_exchange_rates.dart';
import 'purchase_maker_tracking.dart';
import 'purchases/demo_bill_withdrawals.dart';
import 'purchases/demo_credit_note_links.dart';
import 'purchases/demo_inbox_evidence.dart';
import 'purchases/demo_own_decisions.dart';
import 'purchases/demo_purchase_book.dart';
import 'purchases/demo_purchase_documents.dart';
import 'purchases/demo_purchase_reads.dart';
import 'purchases/demo_purchase_rules.dart';
import 'purchases/demo_purchase_settlements.dart';
import 'purchases/demo_purchase_variance.dart';
import 'purchases/demo_purchases_domain.dart';
import 'purchases/demo_supplier_credits.dart';
import 'purchases/demo_to_pay.dart';

export 'purchases/demo_own_decisions.dart' show DemoDecider, DemoDecisionFacts, DemoSoleRecord;
export 'purchases/demo_purchase_variance.dart' show DemoBillOrder;

/// Purchase documents in memory. The server derives the totals and files a
/// member's expense as a receipt through the same bridge; the demo only keeps
/// what the dialog saved, replaying a request id as the server does.
///
/// #4718 -- a thin facade: the state lives in DemoPurchaseBook, which it extends; the reads, the documents' life and
/// the settlements are units under purchases/, the rules pure beside them. What the mixins track (who made and sent
/// a bill, who may decide, the exchange rates) stays here, where they are mixed in.
class FakePurchaseRepository extends DemoPurchaseBook
    with
        DemoInboxEvidence,
        DemoPurchaseExchangeRates,
        DemoPurchaseMakerTracking,
        DemoOwnDecisions,
        DemoBillWithdrawals,
        DemoPurchaseVariance,
        DemoToPay
    implements PurchaseRepository {
  FakePurchaseRepository({
    super.actor,
    this.functionalCurrency = 'EUR',
    super.workspaceId,
  });

  @override
  final String functionalCurrency;

  /// The tax of these documents, stated afterwards and listed; joined with the space's money.
  late PurchaseTaxRepository taxes;

  /// The approved documents as their detail reads.
  List<PurchaseDetail> approvedDocuments() => [
    for (final d in held)
      if (d.summary.state == PurchaseState.approved) _reads.detail(workspaceId ?? '', d.summary.id),
  ];

  /// The recorded rate of each document in another currency.
  Map<String, FxRate> get fxRates => {for (final e in exchangeRates.entries) e.key: e.value.fxRate};

  /// The demo space: two approved claims of the demo members, one untouched
  /// and one part-paid, so the To-pay tab, a payment and a reversal can all
  /// be tried exactly as in production. Dated from [today] (#3292): received
  /// three weeks before, the part payment ten days before, never ahead.
  factory FakePurchaseRepository.demo({
    String Function()? actor,
    DateTime? today,
    String? workspaceId,
  }) {
    final received = demoThreeWeeksBefore(today);
    final arrived = (
      paid: 0,
      allocations: <SettlementAllocation>[],
      received: received,
    );
    return FakePurchaseRepository(actor: actor, workspaceId: workspaceId)
      ..payables.addAll([
        demoClaimRow(
          'demo-claim-1',
          'member-2',
          12000,
          'cleaning supplies',
          settled: arrived,
        ),
        demoClaimRow(
          'demo-claim-3',
          'member-1',
          5400,
          'event catering',
          settled: arrived,
        ),
        demoClaimRow(
          'demo-claim-4',
          'member-2',
          2850,
          'reference books',
          settled: arrived,
        ),
        demoClaimRow(
          'demo-claim-2',
          'member-3',
          8000,
          'coffee',
          settled: (
            paid: 3000,
            received: received,
            allocations: [
              SettlementAllocation(
                id: 'demo-allocation-0',
                isReversal: false,
                amountCents: 3000,
                method: 'bank_transfer',
                reference: 'Demo transfer',
                paidOn: addCalendarDays((today ?? DateTime(2026, 10, 20)), -10),
              ),
            ],
          ),
        ),
      ])
      ..claimRates.addAll({
        'p-demo-claim-1': 20,
        'p-demo-claim-2': 5.5,
        'p-demo-claim-3': 10,
        'p-demo-claim-4': 5.5,
      });
  }

  late final _reads = DemoPurchaseReads(this);
  late final _documents = DemoPurchaseDocuments(this);
  late final _settlements = DemoPurchaseSettlements(this);
  late final _credits = DemoSupplierCredits(this);

  /// A document the demo space already holds (a bill captured, a receipt
  /// awaiting approval or refused).
  void add(PurchaseDetail document) {
    held.add(document);
    if (document.summary.kind == PurchaseKind.bill) {
      billMaker[document.summary.id] = 'member-3';
    }
  }

  /// A supplier bill the demo space already approved: it stands as a payable
  /// to [supplierId], with the payments reported against it so far.
  void addApprovedBill(
    PurchaseDetail bill,
    String supplierId, {
    List<SettlementAllocation> payments = const [],
  }) => _documents.addApproved(bill, supplierId, payments);

  /// A bill sent for approval and waiting for a second person.
  void addPendingBill(PurchaseDetail bill) =>
      add(demoInState(bill, PurchaseState.pending));

  /// #4857 -- every purchase of the business, whoever reads: what the approval queue's own read sees.
  List<PurchaseSummary> allPurchases(String workspaceId) => _reads.purchases(workspaceId);

  @override
  Future<List<PurchaseSummary>> fetchPurchases(String workspaceId) async {
    final all = allPurchases(workspaceId);
    final me = ownOnlyFor?.call();
    if (me == null) return all;
    // #4857 -- a member without finances or purchases rights reads what they submitted: their own receipts, the
    // bills they sent
    bool mine(String id) =>
        billSubmitter[id] == me ||
        billMaker[id] == me ||
        payables.any((p) => p.obligation.purchaseId == id && p.obligation.creditorKind == CreditorKind.member &&
            p.obligation.creditorId == me);
    return [for (final p in all) if (mine(p.id)) p];
  }

  /// The document [purchaseId] as it is kept, without what its reader may do with it: for the figures and the books, which
  /// ask nobody's rights.
  PurchaseDetail document(String workspaceId, String purchaseId) => _reads.detail(workspaceId, purchaseId);

  @override
  Future<PurchaseDetail> fetchDetail(
    String workspaceId,
    String purchaseId,
  ) async {
    var d = _reads.detail(workspaceId, purchaseId);
    // who reads only their own documents is told of no other one
    if (ownOnlyFor?.call() == null) d = demoWithNoteLinks(this, d, rule: await creditNoteRuleOf(workspaceId, d));
    final applied = d.summary.isCreditNote && d.summary.state == PurchaseState.approved;
    return demoWithObligations(
      d,
      [for (final o in d.obligations) await obligationFor(workspaceId, o)],
      creditedGoods: applied ? await creditedGoodsOf?.call(purchaseId) : null,
    );
  }

  @override
  Future<List<PayableRow>> fetchPayables(
    String workspaceId, {
    CreditorKind? kind,
  }) async => [
    for (final r in _reads.payables(workspaceId, kind))
      PayableRow(obligation: await obligationFor(workspaceId, r.obligation), purchase: r.purchase),
  ];

  /// Does [act] on the claim [obligationId], by the rule on one's own; an answered request answers the same again.
  Future<PurchaseObligation> _onClaim(
    String workspaceId,
    String obligationId,
    String requestId, {
    required FutureOr<DemoOwnStep?> Function(PurchaseObligation claim) step,
    required ({SoleDecisionKind what, int? cents, String refusal}) decision,
    required PurchaseObligation Function() act,
  }) async {
    final i = row(obligationId);
    if (i < 0 || settled.containsKey(requestId)) return demoAsRead(this, act());
    final o = payables[i].obligation;
    final done = await decideOwn(
      workspaceId,
      await step(o),
      message: decision.refusal,
      record: () => (
        what: decision.what,
        amountCents: decision.cents ?? o.amountCents,
        currency: o.currency,
        purchaseId: o.purchaseId,
        reference: payables[i].purchase.reference,
      ),
      act: act,
    );
    return demoAsRead(this, done);
  }

  @override
  Future<PurchaseObligation> recordReimbursement(
    String workspaceId,
    ReimbursementCommand command,
  ) => _onClaim(
    workspaceId,
    command.obligationId,
    command.requestId,
    step: (o) async => claimStep(o) ?? await supplierPaymentStep(workspaceId, o),
    decision: (
      what: _isClaim(command.obligationId) ? SoleDecisionKind.claimPaid : SoleDecisionKind.billPaid,
      cents: command.amountCents,
      refusal: 'another person must record this payment',
    ),
    act: () => _settlements.reimburse(command),
  );

  bool _isClaim(String obligationId) {
    final i = row(obligationId);
    return i >= 0 && payables[i].obligation.creditorKind == CreditorKind.member;
  }

  @override
  Future<PurchaseObligation> offsetClaim(
    String workspaceId,
    ClaimOffset offset,
  ) => _onClaim(
    workspaceId,
    offset.obligationId,
    offset.requestId,
    step: (o) => claimStep(o, offset: true),
    decision: (
      what: SoleDecisionKind.claimOffset,
      cents: offset.amountCents,
      refusal: 'another person must offset your own claim',
    ),
    act: () => _settlements.offset(offset),
  );

  @override
  Future<PurchaseState> submitBill(
    String workspaceId,
    String purchaseId,
    int revision,
    String requestId,
  ) async {
    final kind = _documents.submit(purchaseId, revision, requestId);
    if (kind == PurchaseKind.bill) billSubmitter[purchaseId] = actor();
    return PurchaseState.pending;
  }

  @override
  Future<PurchaseState> decideBill(
    String workspaceId,
    String purchaseId,
    int revision, {
    required bool approve,
    required String reason,
    required String requestId,
  }) async {
    requireDemoDecisionAccess(workspaceId);
    final i = doc(purchaseId);
    return decideOwn(
      workspaceId,
      i < 0 ? null : billStep(held[i], approve: approve),
      message: 'another person must decide a purchase you submitted',
      record: () => recordOf(held[i], approve ? SoleDecisionKind.billApproved : SoleDecisionKind.billRejected),
      act: () {
        final state = _documents.decide(purchaseId, revision, approve: approve);
        if (approve) {
          billDecider[purchaseId] = actor();
          holdOnVariance(purchaseId);
        }
        return state;
      },
    );
  }

  /// Applies the note [purchaseId]; what it is refused for before the rule on one's own is asked first, as on the server.
  @override
  Future<PurchaseState> applyCreditNote(
    String workspaceId,
    String purchaseId,
    int revision,
    String requestId,
  ) async {
    requireDemoDecisionAccess(workspaceId);
    if (requests[requestId] == purchaseId) return PurchaseState.approved;
    final note = _credits.draftNote(purchaseId, revision);
    return decideOwn(
      workspaceId,
      creditStep(note),
      message: 'another person must apply a credit note you captured',
      record: () => recordOf(note, SoleDecisionKind.creditApplied),
      act: () => _credits.apply(purchaseId, revision, requestId),
    );
  }

  /// Takes the applied note [purchaseId] back; refused in the order of `take_back_supplier_credit_note_v1`.
  @override
  Future<PurchaseState> takeBackCreditNote(
    String workspaceId,
    String purchaseId,
    int revision, {
    required String reason,
    required String requestId,
  }) async {
    requireDemoDecisionAccess(workspaceId);
    if (reason.trim().isEmpty) throw demoFieldRefused('reason', 'missing', 'state why the credit note is taken back');
    if (requests[requestId] == purchaseId) return PurchaseState.cancelled;
    final note = _credits.appliedNote(purchaseId, revision);
    return decideOwn(
      workspaceId,
      creditStep(note),
      message: 'another person must take back a credit note you captured',
      record: () => recordOf(note, SoleDecisionKind.creditTakenBack),
      act: () => _credits.takeBack(note, reason.trim(), requestId),
    );
  }

  /// Uses what a supplier owes, by the rule on who pays a bill they approved; recorded when it was decided alone.
  @override
  Future<PurchaseObligation> useSupplierCredit(String workspaceId, SupplierCreditCommand command) async {
    await requireRight(workspaceId, 'recordOutgoingPayments', "using a supplier's credit is not available");
    if (settled[command.requestId] case final replay?) return demoAsRead(this, replay);
    final o = _credits.usablePayable(command);
    final done = await decideOwn(
      workspaceId,
      await supplierPaymentStep(workspaceId, o),
      message: 'another person than the approver settles a payable this size',
      record: () => (
        what: SoleDecisionKind.creditApplied,
        amountCents: command.amountCents,
        currency: o.currency,
        purchaseId: o.purchaseId,
        reference: payables[row(o.id)].purchase.reference,
      ),
      act: () => _credits.use(command),
    );
    return demoAsRead(this, done);
  }

  /// What the suppliers owe, read at once by the bank page of the same space.
  List<SupplierCredit> get supplierCredits => _credits.list();

  /// What credit notes took off the payable [o] and a payment in full makes the supplier owe.
  int creditedCents(PurchaseObligation o) => _credits.givable(o).fold(0, (sum, a) => sum + a.amountCents);

  /// Makes the supplier owe [cents] of the notes on the payable [obligationId], for the movement that pays it in full with
  /// [pay]; a refused payment leaves the notes where they were.
  Future<T> givingBackCredit<T>(String obligationId, int revision, int cents, Future<T> Function() pay) =>
      _credits.givingBack(obligationId, revision, cents, pay);

  /// What the suppliers owe, for the space these documents belong to.
  @override
  Future<List<SupplierCredit>> fetchSupplierCredits(String workspaceId) async =>
      holds(workspaceId) ? _credits.list() : const [];

  @override
  Future<PurchaseObligation> reverseAllocation(
    String workspaceId, {
    required String allocationId,
    required int revision,
    required String reason,
    required String requestId,
  }) {
    final payment = [
      for (final r in payables)
        for (final a in r.obligation.allocations)
          if (a.id == allocationId) (claim: r.obligation.id, cents: a.amountCents),
    ].firstOrNull;
    return _onClaim(
      workspaceId,
      payment?.claim ?? '',
      requestId,
      step: claimStep,
      decision: (
        what: SoleDecisionKind.paymentReversed,
        cents: payment?.cents,
        refusal: 'another person must reverse the payment of your own claim',
      ),
      act: () => _settlements.reverse(
        allocationId: allocationId,
        revision: revision,
        reason: reason,
        requestId: requestId,
      ),
    );
  }

  @override
  Future<PurchaseObligation> releaseHold(
    String workspaceId, {
    required String obligationId,
    required int revision,
    required String reason,
    required String requestId,
  }) async {
    requireDemoDecisionAccess(workspaceId);
    return _onClaim(
      workspaceId,
      obligationId,
      requestId,
      step: releaseStep,
      decision: (
        what: SoleDecisionKind.holdReleased,
        cents: null,
        refusal: 'another person releases a bill you submitted',
      ),
      act: () => _settlements.release(obligationId, revision: revision, reason: reason, requestId: requestId),
    );
  }

  /// #4968 -- a supplier bill the demo space approved against an order whose accepted goods it exceeds: its payable
  /// stands held for the variance, [expectedCents] being what the goods came to.
  void addHeldBill(PurchaseDetail bill, String supplierId, {required int expectedCents}) {
    _documents.addApproved(bill, supplierId, const []);
    final o = payables.first.obligation;
    store(0, demoHeld(o, expectedCents));
  }

  /// #4964 -- the bills [billOrders] files under [orderId], as the comparison with that order reads them, each with what the
  /// notes applied to it took off its prices.
  List<MatchBill> orderBills(Map<String, String> billOrders, String orderId) => [
    for (final d in held)
      if (billOrders[d.summary.id] == orderId)
        _matchBill(d, priceCredits: [
          for (final n in demoNotesOf(this, d.summary.id)) ...n.lines.where((l) => l.priceOnly),
        ]),
  ];

  static MatchBill _matchBill(PurchaseDetail d, {List<PurchaseLine> priceCredits = const []}) => MatchBill(
    id: d.summary.id,
    reference: d.summary.reference,
    approved: d.summary.state == PurchaseState.approved,
    pending: d.summary.state == PurchaseState.pending,
    credit: d.summary.kind == PurchaseKind.creditNote,
    withdrawn: const {PurchaseState.cancelled, PurchaseState.rejected}.contains(d.summary.state),
    stateWire: d.summary.stateWire.isEmpty ? d.summary.state.name : d.summary.stateWire,
    grossCents: d.summary.grossCents,
    currency: d.summary.currency,
    lines: [for (final l in d.lines) _matchLine(l)],
    priceCredits: [for (final l in priceCredits) _matchLine(l)],
  );

  static MatchBillLine _matchLine(PurchaseLine l) => MatchBillLine(
    serviceId: l.serviceId,
    description: l.description,
    quantity: orderQuantityOf(l.quantity),
    unit: l.unit,
    netCents: lineNetCents(netCents: l.netCents, grossCents: l.grossCents, taxCents: l.taxCents),
    advance: l.purpose == PurchasePurpose.prepayment || l.purpose == PurchasePurpose.deposit,
  );

  /// The draft's category alone, as `set_purchase_category_v1` changes it: refused with DKX01 for a category the
  /// business does not offer, or a retired one the draft does not already hold.
  @override
  Future<PurchaseCategorySet> setBillCategory(
    String workspaceId,
    String requestId,
    PurchaseBillCategoryChange change,
  ) async => _documents.setCategory(requestId, change, offered: await offeredCategories(workspaceId));

  /// Saves [draft] under [requestId] and returns its id, refused in the order of `save_purchase_draft_v1`: a lost
  /// reply retried answers the same; a supplier bill or credit note from someone without the right to capture bills
  /// is refused next (`demoRefuseDraftKind`), whether it is new or names a document; then a debit another live bill
  /// names (DKB01); then what `DemoPurchaseDocuments.save` refuses for an edit, a new draft and its category.
  @override
  Future<String> saveDraft(
    String workspaceId,
    String requestId,
    PurchaseDraft draft,
  ) async {
    final mayCapture = mayCaptureBills?.call(workspaceId) ?? true;
    // the server answers a replay first, then reads the right from the draft's own kind before anything else, the
    // debit a new bill names included
    if (!requests.containsKey(requestId)) demoRefuseDraftKind(draft, mayCapture: mayCapture);
    // #5201 -- a debit is named by one live bill at a time, as the server's index keeps it.
    final line = draft is PurchaseBillDraft && draft.purchaseId == null ? draft.sourceBankLineId : null;
    if (line != null && !requests.containsKey(requestId) && sourceLines.entries.any((e) => e.value == line &&
        documents.any((d) => d.summary.id == e.key &&
            d.summary.state != PurchaseState.rejected && d.summary.state != PurchaseState.cancelled))) {
      throw const PostgrestException(message: 'this bank movement already has a bill', code: DkCode.dkb01);
    }
    final (:id, :saved, :added) = _documents.save(
      requestId,
      draft,
      offered: await offeredCategories(workspaceId),
      mayCapture: mayCapture,
    );
    if (added && line != null) sourceLines[id] = line;
    if (saved == null) return id;
    if (added && saved.summary.kind != PurchaseKind.memberReceipt) {
      billMaker[id] = actor();
    }
    if (draft case PurchaseBillDraft(:final exchangeRate?) || SupplierCreditNoteDraft(:final exchangeRate?)) {
      rememberRate(saved.summary, exchangeRate);
    }
    return id;
  }
}
