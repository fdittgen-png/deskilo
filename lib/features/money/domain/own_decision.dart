// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A decision on what is the reader's own: a bill they captured or sent, a claim owed to them, a payable they approved.
// Another person takes it, unless the reader is the only one who can or the business allows it up to an amount. The
// server decides both on every write; what it answers here only says what a page may offer.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// Why somebody may take a decision on what is their own.
enum OwnDecisionRule {
  /// Nobody else of the business can take it; it is recorded as taken alone.
  sole,

  /// The amount is below what the business lets one person decide.
  limit;

  /// The rule [raw] names. Null: no rule lifts it, and so for a word this app does not know, which offers nothing.
  static OwnDecisionRule? fromWire(String? raw) => values.where((v) => v.name == raw).firstOrNull;
}

/// For whom a decision waits: the names the server gives (at most five) and how many more people there are.
typedef DecisionWaits = ({List<String> who, int more});

/// Nobody is named.
const DecisionWaits noDecisionWaits = (who: [], more: 0);

/// The `who` and `more` of [json], as every answer about a decision carries them.
DecisionWaits decisionWaitsOf(JsonReader json) => (
  who: [
    for (final name in json.list('who'))
      if (name is String) name,
  ],
  more: json.intOrNull('more') ?? 0,
);

/// The next step on a payable when it is a decision on what is the reader's own.
class ObligationOwn {
  const ObligationOwn({this.rule, this.offsetRule, this.waits = noDecisionWaits});

  factory ObligationOwn.fromJson(JsonReader json) => ObligationOwn(
    rule: OwnDecisionRule.fromWire(json.stringOrNull('rule')),
    offsetRule: OwnDecisionRule.fromWire(json.stringOrNull('offset_rule')),
    waits: decisionWaitsOf(json),
  );

  /// Why the reader may take it all the same; null: another person does.
  final OwnDecisionRule? rule;

  /// The same for an offset against an invoice, which asks for a second right.
  final OwnDecisionRule? offsetRule;

  /// For whom it waits when the reader may not take it.
  final DecisionWaits waits;
}

/// What was decided by the only person who could; its name is the word the server records.
enum SoleDecisionKind {
  billApproved('bill_approved'),
  billRejected('bill_rejected'),
  holdReleased('hold_released'),
  creditApplied('credit_applied'),
  claimOffset('claim_offset'),
  claimPaid('claim_paid'),
  paymentReversed('payment_reversed'),
  billPaid('bill_paid');

  const SoleDecisionKind(this.wire);

  /// The server's word.
  final String wire;

  /// The name the wording chooses by for the server's [word]; a word this app does not know gets the general one.
  static String nameOf(String word) => values.where((v) => v.wire == word).firstOrNull?.name ?? 'other';
}

/// One decision taken alone on a document, as its page lists it.
class SoleDecision {
  const SoleDecision({
    required this.id,
    required this.what,
    required this.amountCents,
    required this.currency,
    required this.at,
    required this.who,
  });

  factory SoleDecision.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'decision taken alone');
    return SoleDecision(
      id: r.string('id'),
      what: r.stringOr('what'),
      amountCents: r.intOrNull('amount_cents') ?? 0,
      currency: r.stringOr('currency'),
      at: DateTime.tryParse(r.stringOr('at')),
      who: r.stringOr('who'),
    );
  }

  final String id;

  /// The server's word for what was done ([SoleDecisionKind.wire], or one this app does not know yet).
  final String what;
  final int amountCents;
  final String currency;
  final DateTime? at;

  /// The name of the person who decided; empty when they have none.
  final String who;
}

/// What the reader can do now with a bill or a credit note, and for whom it waits otherwise.
class PurchaseDecisionState {
  const PurchaseDecisionState({
    required this.revision,
    this.rule,
    this.canApprove = false,
    this.canReject = false,
    this.maySetLimit = false,
    this.waits = noDecisionWaits,
    this.history = const [],
  });

  factory PurchaseDecisionState.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase_decision_state_v1');
    return PurchaseDecisionState(
      revision: r.integer('revision'),
      rule: OwnDecisionRule.fromWire(r.stringOrNull('rule')),
      canApprove: r.boolOr('can_approve', fallback: false),
      canReject: r.boolOr('can_reject', fallback: false),
      maySetLimit: r.boolOr('may_set_limit', fallback: false),
      waits: decisionWaitsOf(r),
      history: [for (final h in r.list('history')) SoleDecision.fromJson(h)],
    );
  }

  /// The version of the document this answer is about.
  final int revision;

  /// Why the reader may decide their own document; null when it is not theirs, or waits.
  final OwnDecisionRule? rule;

  /// The reader may approve the bill, or apply the credit note to its bill.
  final bool canApprove;
  final bool canReject;

  /// The reader may change the amount below which one person decides their own.
  final bool maySetLimit;
  final DecisionWaits waits;

  /// What was decided alone on the document, newest first.
  final List<SoleDecision> history;
}

/// The read behind the decision on a purchase document: the same from every place its page is opened from.
abstract interface class PurchaseDecisionReads {
  /// What the reader can do now with the document [purchaseId] of [workspaceId].
  Future<PurchaseDecisionState> decision(String workspaceId, String purchaseId);
}
