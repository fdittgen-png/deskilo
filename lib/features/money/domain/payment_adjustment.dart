// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a payment provider reported about an online payment afterwards: refunds, disputes and fees, what the business said
// each of them was, and what they leave of the payment. Nothing here books anything.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// What the provider reported.
enum AdjustmentKind {
  refund,
  dispute,
  fee,

  /// A kind a newer server knows.
  unknown;

  static AdjustmentKind fromWire(String? wire) => values.where((k) => k != unknown && k.name == wire).firstOrNull ?? unknown;
}

/// Where a refund, a dispute or a fee stands at the provider.
enum AdjustmentState {
  open,
  done,
  failed,
  won,
  lost,

  /// The dispute is over and the provider did not say for whom.
  ended,

  /// A state a newer server knows.
  unknown;

  static AdjustmentState fromWire(String? wire) => values.where((s) => s != unknown && s.name == wire).firstOrNull ?? unknown;
}

/// What a person says a record was.
enum AdjustmentWhat {
  creditNote('credit_note'),
  refund('refund'),
  fee('fee'),
  words('words'),

  /// Looked at in an earlier app, which did not ask what it was; never offered.
  earlierApp('earlier_app'),

  /// An answer a newer app gave.
  unknown('');

  const AdjustmentWhat(this.wire);

  /// The word the server stores.
  final String wire;

  static AdjustmentWhat fromWire(String? wire) => values.where((w) => w != unknown && w.wire == wire).firstOrNull ?? unknown;
}

/// Whether the customer owes the money again.
enum OwesAgain {
  yes,
  no,
  undecided;

  static OwesAgain? fromWire(String? wire) => values.where((o) => o.name == wire).firstOrNull;
}

/// One answer of a person of the business to a record. Only who sees the finances reads it.
class AdjustmentAnswer {
  const AdjustmentAnswer({
    required this.what,
    required this.saidAt,
    this.owes,
    this.sentence = '',
    this.saidByMemberId,
    this.beforeTurn = false,
    this.creditNoteId,
    this.creditNoteNumber = '',
    this.refundId,
    this.refundCents,
    this.refundPaidAt,
  });

  factory AdjustmentAnswer.fromJson(JsonReader r) {
    return AdjustmentAnswer(
      what: AdjustmentWhat.fromWire(r.stringOrNull('what')),
      saidAt: r.dateTime('said_at'),
      owes: OwesAgain.fromWire(r.stringOrNull('owes')),
      sentence: r.stringOrNull('sentence') ?? '',
      saidByMemberId: r.stringOrNull('said_by'),
      beforeTurn: r.boolOr('before_turn', fallback: false),
      creditNoteId: r.stringOrNull('credit_note_id'),
      creditNoteNumber: r.stringOrNull('credit_note_number') ?? '',
      refundId: r.stringOrNull('refund_id'),
      refundCents: r.intOrNull('refund_cents'),
      refundPaidAt: r.dateTimeOrNull('refund_paid_at'),
    );
  }

  final AdjustmentWhat what;
  final DateTime saidAt;

  /// Null: not asked (a fee, an earlier app).
  final OwesAgain? owes;
  final String sentence;

  /// Null: not kept, or the person's record is gone.
  final String? saidByMemberId;

  /// Whether the provider turned the record after this was said.
  final bool beforeTurn;
  final String? creditNoteId;
  final String creditNoteNumber;
  final String? refundId;
  final int? refundCents;
  final DateTime? refundPaidAt;
}

/// One refund, dispute or fee of an online payment.
class PaymentAdjustment {
  const PaymentAdjustment({
    required this.id,
    required this.kind,
    required this.state,
    required this.reportedAt,
    this.stateWire = '',
    this.amountCents,
    this.currency = '',
    this.day,
    this.holds = true,
    this.waits = false,
    this.answers = const [],
  });

  factory PaymentAdjustment.fromJson(JsonReader r) {
    return PaymentAdjustment(
      id: r.string('id'),
      kind: AdjustmentKind.fromWire(r.stringOrNull('kind')),
      state: AdjustmentState.fromWire(r.stringOrNull('state')),
      stateWire: r.string('state'),
      amountCents: r.intOrNull('amount_cents'),
      currency: r.stringOrNull('currency') ?? '',
      day: r.dateTimeOrNull('day'),
      reportedAt: r.dateTime('reported_at'),
      holds: r.boolOr('holds', fallback: false),
      waits: r.boolOr('waits', fallback: false),
      answers: r.objects('answers', AdjustmentAnswer.fromJson),
    );
  }

  final String id;
  final AdjustmentKind kind;
  final AdjustmentState state;

  /// The state as the server wrote it: an answer names the state the person saw.
  final String stateWire;

  /// In minor units of [currency]; null: the provider did not report it. Never read as zero.
  final int? amountCents;
  final String currency;

  /// The provider's day; null: not reported.
  final DateTime? day;
  final DateTime reportedAt;

  /// Whether it took or holds money of the payment. A fee never does.
  final bool holds;

  /// Whether a person still has to say what it was.
  final bool waits;

  /// What was said, the newest first.
  final List<AdjustmentAnswer> answers;
}

/// What refunds and disputes leave of a payment: the one line over the records of its page.
class PaymentRemainder {
  const PaymentRemainder._({required this.gone, required this.unreported, required this.others, required this.goneCents, required this.leftCents});

  /// Reads it from the [records] of a payment of [paidCents] in [currency].
  factory PaymentRemainder.of({required int paidCents, required String currency, required List<PaymentAdjustment> records}) {
    final holding = [for (final r in records) if (r.holds && r.kind != AdjustmentKind.fee) r];
    final unreported = holding.any((r) => r.amountCents == null);
    final gone = [for (final r in holding) if (r.amountCents != null && r.currency == currency) r];
    final others = [for (final r in holding) if (r.amountCents != null && r.currency != currency) r];
    final sum = unreported ? null : gone.fold<int>(0, (a, r) => a + r.amountCents!);
    return PaymentRemainder._(
      gone: gone,
      unreported: unreported,
      others: others,
      goneCents: sum,
      // money taken in another currency is in no sum, so what is left of the payment is not known beside it
      leftCents: sum == null || others.isNotEmpty || sum > paidCents ? null : paidCents - sum,
    );
  }

  /// The refunds and disputes that took or hold money in the payment's currency, with their amounts.
  final List<PaymentAdjustment> gone;

  /// Whether one of them came without its amount: then there is no sum and nothing "left".
  final bool unreported;

  /// Those in another currency: each stands by itself.
  final List<PaymentAdjustment> others;

  /// The sum of [gone]; null where an amount was not reported.
  final int? goneCents;

  /// What is left of the payment; null where that is not known or [overPaid] says why.
  final int? leftCents;

  /// Whether a refund and a dispute together are more than the payment of [paidCents]: they may be about the same money.
  bool overPaid(int paidCents) => (goneCents ?? 0) > paidCents;
}
