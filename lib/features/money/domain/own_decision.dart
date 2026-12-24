// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A decision on what is the reader's own: a bill they captured or sent, a claim owed to them, a payable they approved.
// Another person takes it, unless the reader is the only one who can or the business allows it up to an amount. The
// server decides both on every write; what it answers here only says what a page may offer.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/decision_waits.dart';

export '../../../core/codes/decision_waits.dart';
export '../../../core/codes/sole_decision_kind.dart';

/// Why somebody may take a decision on what is their own.
enum OwnDecisionRule {
  /// Nobody else of the business can take it; it is recorded as taken alone.
  sole('sole'),

  /// The amount is below what the business lets one person decide.
  limit('limit'),

  /// The owner tries it on a side that only ever was a test side; it is recorded as taken alone there.
  testSide('test_side');

  const OwnDecisionRule(this.wire);

  /// The server's word for it.
  final String wire;

  /// Whether a decision under this rule is kept in the history as taken alone.
  bool get recorded => this != limit;

  /// The rule [raw] names. Null: no rule lifts it, and so for a word this app does not know, which offers nothing.
  static OwnDecisionRule? fromWire(String? raw) => values.where((v) => v.wire == raw).firstOrNull;
}

/// Who would take the decision on the live side: the `live` of [json], given only where the test side lets the owner decide.
DecisionWaits _liveOf(JsonReader json) => switch (json.objectOrNull('live')) {
  final live? => decisionWaitsOf(live),
  null => noDecisionWaits,
};

/// The next step on a payable when it is a decision on what is the reader's own.
class ObligationOwn {
  const ObligationOwn({this.rule, this.offsetRule, this.waits = noDecisionWaits, this.live = noDecisionWaits});

  factory ObligationOwn.fromJson(JsonReader json) => ObligationOwn(
    rule: OwnDecisionRule.fromWire(json.stringOrNull('rule')),
    offsetRule: OwnDecisionRule.fromWire(json.stringOrNull('offset_rule')),
    waits: decisionWaitsOf(json),
    live: _liveOf(json),
  );

  /// Why the reader may take it all the same; null: another person does.
  final OwnDecisionRule? rule;

  /// The same for an offset against an invoice, which asks for a second right.
  final OwnDecisionRule? offsetRule;

  /// For whom it waits when the reader may not take it.
  final DecisionWaits waits;

  /// Who would take it on the live side, when the reader may only because this is the test side.
  final DecisionWaits live;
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
    this.testSide = false,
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
      testSide: r.boolOr('test_side', fallback: false),
    );
  }

  final String id;

  /// The server's word for what was done (a wire word of SoleDecisionKind, or one this app does not know yet).
  final String what;
  final int amountCents;
  final String currency;
  final DateTime? at;

  /// The name of the person who decided; empty when they have none.
  final String who;

  /// Whether it was decided on the test side.
  final bool testSide;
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
    this.live = noDecisionWaits,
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
      live: _liveOf(r),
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

  /// Who would decide it on the live side, when the reader may only because this is the test side.
  final DecisionWaits live;

  /// What was decided alone on the document, newest first.
  final List<SoleDecision> history;
}

/// The read behind the decision on a purchase document: the same from every place its page is opened from.
abstract interface class PurchaseDecisionReads {
  /// What the reader can do now with the document [purchaseId] of [workspaceId].
  Future<PurchaseDecisionState> decision(String workspaceId, String purchaseId);
}
