// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's rule on what is one's own, as the server keeps it (may_decide_own): another person decides, unless nobody
// else can or the amount is below what the business lets one person decide. What was decided alone is recorded once.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show AccountingAmount, Currencies, FxRate, RoundingPolicy, convert;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../purchase_exchange_rates.dart';
import '../purchase_maker_tracking.dart';
import 'demo_purchase_book.dart';
import 'demo_purchases_domain.dart';

/// Somebody who can decide: an active member with a login, and the wire names of the rights they hold.
typedef DemoDecider = ({String id, String name, Set<String> rights});

/// What the rule reads of the business: its people, its two amounts in whole units, whether its settings can be
/// changed, and the moment a decision is recorded at.
typedef DemoDecisionFacts = ({
  List<DemoDecider> people,
  int limitUnits,
  int checkerUnits,
  bool settingsOn,
  // the business is on its test side now, which its history says
  bool testSide,
  // the actor owns a business that only ever was a test side, and takes the second decision there too
  bool practises,
  DateTime now,
});

/// One step on what is the actor's own: the right it asks for ([also] a second one) and the amount the limit is compared
/// with, in the currency of the business (null: nothing says how large it is, or none lifts the rule).
typedef DemoOwnStep = ({String right, String? also, int? amountCents});

/// What is recorded when the step was taken alone.
typedef DemoSoleRecord = ({
  SoleDecisionKind what,
  int amountCents,
  String currency,
  String purchaseId,
  String reference,
});

/// The right that approves a bill and applies a credit note, by its wire name.
const approveExpensesRight = 'approveExpenses';

const _approve = approveExpensesRight;
const _pay = 'recordOutgoingPayments';
const _invoice = 'issueInvoices';

/// The most names a refusal and a page give.
const _namesShown = 5;

/// The rule on one's own, over the Demo's purchases and who made them.
mixin DemoOwnDecisions on DemoPurchaseBook, DemoPurchaseExchangeRates, DemoPurchaseMakerTracking
    implements PurchaseDecisionReads {
  /// Who can decide, read at the moment of the decision. Null (a test that wires none): nothing is anybody's own.
  Future<DemoDecisionFacts> Function(String workspaceId)? decisionFacts;

  /// Told once per decision taken alone, so that the business's activity log carries it.
  void Function(String actorId, DemoSoleRecord record)? onSoleDecision;

  /// The decisions taken alone, by document, newest first.
  final Map<String, List<SoleDecision>> _alone = {};

  /// Who approved each bill, for the rule on who records its payment.
  final Map<String, String> billDecider = {};

  /// The rate from [currency] into the business's own by which a limit measures the actor: the one recorded with the
  /// document [purchaseId], when somebody else recorded it; null otherwise. The books use the rate whoever wrote it.
  FxRate? _rateForLimit(String purchaseId, String currency) {
    final held = exchangeRates[purchaseId]?.fxRate;
    final recorder = rateRecorder[purchaseId];
    if (held == null || recorder == null || recorder == actor()) return null;
    return held.base == currency && held.quote == functionalCurrency ? held : null;
  }

  bool _isOurs(String currency) => currency.isEmpty || currency == functionalCurrency;

  /// [cents] of the document [purchaseId], which is in [currency], as a limit measures the actor by them: as they are in
  /// the business's own currency, otherwise at the rate somebody else recorded; null without one. The server's
  /// purchase_amount_functional.
  int? inOurCurrency(String purchaseId, int cents, String currency) {
    if (_isOurs(currency)) return cents;
    final rate = _rateForLimit(purchaseId, currency);
    return rate == null ? null : convert(AccountingAmount(currency, cents), rate, RoundingPolicy.halfUp).minor;
  }

  /// [units], as a setting of the business keeps an amount, in the smallest unit of its currency.
  int limitMinor(int units) => units * Currencies.minorPerMajor(functionalCurrency);

  List<DemoDecider> _others(DemoDecisionFacts facts, DemoOwnStep step) => [
    for (final p in facts.people)
      if (p.id != actor() && p.rights.contains(step.right) && (step.also == null || p.rights.contains(step.also))) p,
  ];

  OwnDecisionRule? _rule(DemoDecisionFacts facts, DemoOwnStep step) {
    final mine = facts.people.where((p) => p.id == actor()).firstOrNull?.rights ?? const <String>{};
    if (!mine.contains(step.right) || (step.also != null && !mine.contains(step.also))) return null;
    if (_others(facts, step).isEmpty) return OwnDecisionRule.sole;
    final cents = step.amountCents;
    if (cents != null && cents < limitMinor(facts.limitUnits)) return OwnDecisionRule.limit;
    return facts.practises ? OwnDecisionRule.testSide : null;
  }

  DecisionWaits _waits(DemoDecisionFacts facts, DemoOwnStep step) {
    final names = [for (final p in _others(facts, step)) p.name]..sort();
    final shown = names.where((n) => n.isNotEmpty).take(_namesShown).toList();
    return (who: shown, more: names.length - shown.length);
  }

  /// Refuses [step] with the server's [message] and who can take it.
  Never _refuseOwn(DemoDecisionFacts facts, DemoOwnStep step, String message) {
    final waits = _waits(facts, step);
    throw PostgrestException(
      message: message,
      code: DkCode.dkx11,
      details: jsonEncode({'problem': 'self', 'who': waits.who, 'more': waits.more, 'limit': facts.limitUnits}),
    );
  }

  /// Refuses a cost of [cents] booked from the bank from the limit of the business on, when the actor may not approve
  /// it alone as a bill; below the limit the right for the movement is enough.
  Future<void> requireCostAlone(String workspaceId, int cents) async {
    final facts = await decisionFacts?.call(workspaceId);
    if (facts == null || cents < limitMinor(facts.limitUnits)) return;
    final DemoOwnStep step = (right: _approve, also: null, amountCents: cents);
    if (_rule(facts, step) == null) _refuseOwn(facts, step, 'another person must approve this cost');
  }

  /// Refuses [step] with the server's [message] when somebody else has to take it; decides and records nothing.
  Future<void> requireOwn(String workspaceId, DemoOwnStep? step, {required String message}) async {
    final facts = step == null ? null : await decisionFacts?.call(workspaceId);
    if (step != null && facts != null && _rule(facts, step) == null) _refuseOwn(facts, step, message);
  }

  /// The document [d] as a decision taken alone names it.
  DemoSoleRecord recordOf(PurchaseDetail d, SoleDecisionKind what) => (
    what: what,
    amountCents: d.grossCents,
    currency: d.summary.currency.isEmpty ? functionalCurrency : d.summary.currency,
    purchaseId: d.summary.id,
    reference: d.summary.reference,
  );

  /// Does [act], a step on what is the actor's own when [step] is given: refused with the server's [message] and who
  /// can take it, or recorded as [record] when it was taken alone.
  Future<T> decideOwn<T>(
    String workspaceId,
    DemoOwnStep? step, {
    required String message,
    required DemoSoleRecord Function() record,
    required T Function() act,
  }) async {
    final facts = step == null ? null : await decisionFacts?.call(workspaceId);
    if (step == null || facts == null) return act();
    final rule = _rule(facts, step);
    if (rule == null) {
      _refuseOwn(facts, step, message);
    }
    final taken = rule.recorded ? record() : null;
    final done = act();
    if (taken != null) _record(facts, taken);
    return done;
  }

  void _record(DemoDecisionFacts facts, DemoSoleRecord r) {
    final held = _alone.putIfAbsent(r.purchaseId, () => []);
    held.insert(
      0,
      SoleDecision(
        id: 'demo-sole-${r.purchaseId}-${held.length + 1}',
        what: r.what.wire,
        amountCents: r.amountCents,
        currency: r.currency,
        at: facts.now,
        who: facts.people.where((p) => p.id == actor()).firstOrNull?.name ?? '',
        testSide: facts.testSide,
      ),
    );
    onSoleDecision?.call(actor(), r);
  }

  /// The approval or the rejection of the bill [d] when the actor captured or sent it.
  DemoOwnStep? billStep(PurchaseDetail d, {required bool approve}) => isDemoMaker(d.summary.id)
      ? (right: _approve, also: null, amountCents: approve ? _grossOf(d) : null)
      : null;

  /// What the document [d] comes to in the currency of the business; null when no rate counts.
  int? _grossOf(PurchaseDetail d) => inOurCurrency(d.summary.id, d.grossCents, d.summary.currency);

  /// The application of the credit note [d], or the tax stated on the approved bill [d], when the actor captured it.
  DemoOwnStep? creditStep(PurchaseDetail d) => isDemoMaker(d.summary.id)
      ? (right: _approve, also: null, amountCents: _grossOf(d))
      : null;

  /// Who may apply a note recorded for the approved bill [d], asked before the note is written; null for every other
  /// document and for a person who records no bills.
  Future<CreditNoteRule?> creditNoteRuleOf(String workspaceId, PurchaseDetail d) async {
    final s = d.summary;
    if (s.kind != PurchaseKind.bill || s.state != PurchaseState.approved) return null;
    if (mayCaptureBills?.call(workspaceId) == false) return null;
    final facts = await decisionFacts?.call(workspaceId);
    final rights = facts?.people.where((p) => p.id == actor()).firstOrNull?.rights;
    final decides = mayDecide?.call(workspaceId) != false && (rights == null || rights.contains(_approve));
    if (facts == null) return CreditNoteRule(decides: decides, anyAmount: decides);
    const step = (right: _approve, also: null, amountCents: null);
    return CreditNoteRule(
      decides: decides,
      anyAmount: _rule(facts, step) != null,
      // a note in another currency has the rate of the person who records it, which does not count for them
      belowCents: _isOurs(s.currency) ? limitMinor(facts.limitUnits) : 0,
      waits: _waits(facts, step),
    );
  }

  /// Refuses with [message] when the actor is known and does not hold [right], as the server does before anything else.
  Future<void> requireRight(String workspaceId, String right, String message) async {
    final people = (await decisionFacts?.call(workspaceId))?.people ?? const <DemoDecider>[];
    final me = people.where((p) => p.id == actor()).firstOrNull;
    if (me != null && !me.rights.contains(right)) throw PostgrestException(message: message, code: DkCode.dkn01);
  }

  bool _mine(PurchaseObligation o) => o.creditorKind == CreditorKind.member && o.creditorId == actor();

  /// A payment of the claim [o] (its reversal, or its offset when [offset]) when it is owed to the actor. The amount is
  /// the whole claim, so that a payment in parts is judged as one.
  DemoOwnStep? claimStep(PurchaseObligation o, {bool offset = false}) => _mine(o)
      ? (right: _pay, also: offset ? _invoice : null, amountCents: _amountOf(o))
      : null;

  /// The whole of [o] in the currency of the business; null when no rate counts.
  int? _amountOf(PurchaseObligation o) => inOurCurrency(o.purchaseId, o.amountCents, o.currency);

  /// The release of the held payable [o] when the actor captured or sent its bill.
  DemoOwnStep? releaseStep(PurchaseObligation o) => isDemoMaker(o.purchaseId)
      ? (right: _approve, also: null, amountCents: _amountOf(o))
      : null;

  /// The payment of the supplier's payable [o] when the actor approved it and the business wants another person to
  /// record payments from its size on; no amount lifts that, and a payable without a rate that counts is large.
  Future<DemoOwnStep?> supplierPaymentStep(String workspaceId, PurchaseObligation o) async {
    if (o.creditorKind != CreditorKind.supplier || billDecider[o.purchaseId] != actor()) return null;
    final units = (await decisionFacts?.call(workspaceId))?.checkerUnits ?? 0;
    if (units <= 0) return null;
    final amount = _amountOf(o);
    return amount == null || amount >= limitMinor(units) ? (right: _pay, also: null, amountCents: null) : null;
  }

  /// [o] as the actor reads it: whether it is owed to them, and what they may do with their own.
  Future<PurchaseObligation> obligationFor(String workspaceId, PurchaseObligation o) async {
    final step = o.state == ObligationState.held
        ? releaseStep(o)
        : claimStep(o) ?? await supplierPaymentStep(workspaceId, o);
    final facts = step == null ? null : await decisionFacts?.call(workspaceId);
    if (step == null || facts == null) return o;
    final rule = _rule(facts, step);
    final offset = claimStep(o, offset: true);
    return _owned(
      o,
      mine: _mine(o),
      own: ObligationOwn(
        rule: rule,
        offsetRule: offset == null ? null : _rule(facts, offset),
        waits: rule == null ? _waits(facts, step) : noDecisionWaits,
        live: rule == OwnDecisionRule.testSide ? _waits(facts, step) : noDecisionWaits,
      ),
    );
  }

  /// Whether nobody else of [workspaceId] can decide a bill of the actor.
  Future<bool> decidesBillsAlone(String workspaceId) async {
    final facts = await decisionFacts?.call(workspaceId);
    return facts != null &&
        _rule(facts, (right: _approve, also: null, amountCents: null)) == OwnDecisionRule.sole;
  }

  /// Whether the amount below which one person decides their own can be offered: to who may change it, while the
  /// settings are used, and only where it would help, so not for a document nobody can measure.
  bool _maySetLimit(DemoDecisionFacts facts, Set<String> rights, PurchaseDetail d) =>
      facts.settingsOn && rights.contains('manageBilling') && _grossOf(d) != null;

  @override
  Future<PurchaseDecisionState> decision(String workspaceId, String purchaseId) async {
    final i = doc(purchaseId);
    final history = List<SoleDecision>.unmodifiable(_alone[purchaseId] ?? const <SoleDecision>[]);
    // a claim's receipt with no document of its own: only what was done with the claim
    if (i < 0) return PurchaseDecisionState(revision: 1, history: history);
    final d = held[i];
    final s = d.summary;
    final credit = s.kind == PurchaseKind.creditNote;
    final open = credit
        ? s.state == PurchaseState.draft
        : s.kind == PurchaseKind.bill && s.state == PurchaseState.pending;
    if (!open) return PurchaseDecisionState(revision: d.revision, history: history);
    final facts = await decisionFacts?.call(workspaceId);
    final rights = facts?.people.where((p) => p.id == actor()).firstOrNull?.rights;
    final decides = mayDecide?.call(workspaceId) != false && (rights == null || rights.contains(_approve));
    final own = facts == null ? null : (credit ? creditStep(d) : billStep(d, approve: true));
    final rule = own == null || !decides ? null : _rule(facts!, own);
    final can = decides && (own == null || rule != null);
    return PurchaseDecisionState(
      revision: d.revision,
      rule: rule,
      canApprove: can,
      canReject: !credit && decides && (own == null || (rule?.recorded ?? false)),
      maySetLimit: own != null && decides && _maySetLimit(facts!, rights!, d),
      waits: can || facts == null
          ? noDecisionWaits
          : _waits(facts, (right: _approve, also: null, amountCents: null)),
      live: rule == OwnDecisionRule.testSide ? _waits(facts!, own!) : noDecisionWaits,
      history: history,
    );
  }
}

/// [o] as somebody reads it: [mine] when it is owed to them, [own] what they may do with their own.
PurchaseObligation _owned(PurchaseObligation o, {required bool mine, required ObligationOwn own}) =>
    PurchaseObligation(
      id: o.id,
      purchaseId: o.purchaseId,
      creditorKind: o.creditorKind,
      creditorId: o.creditorId,
      creditorName: o.creditorName,
      amountCents: o.amountCents,
      currency: o.currency,
      state: o.state,
      dueOn: o.dueOn,
      paidCents: o.paidCents,
      appliedCents: o.appliedCents,
      remainingCents: o.remainingCents,
      revision: o.revision,
      mine: mine,
      own: own,
      allocations: o.allocations,
      appliedInvoice: o.appliedInvoice,
      hold: o.hold,
      creditNotes: o.creditNotes,
      withdrawal: o.withdrawal,
    );
