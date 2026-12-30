// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An online payment with what its provider reported about it afterwards, and what a person may say of one record.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'payment_adjustment.dart';
import 'payment_intent.dart';

// a payment is read together with its records and the attempt it came from
export 'payment_adjustment.dart';
export 'payment_intent.dart';

/// A credit note or a recorded refund of the customer that an answer can name.
class AdjustmentDocument {
  const AdjustmentDocument({required this.id, required this.number, required this.day, required this.cents, required this.currency});

  factory AdjustmentDocument.fromJson(JsonReader r) => AdjustmentDocument(
    id: r.string('id'),
    number: r.stringOrNull('number') ?? '',
    day: r.dateTime('day'),
    cents: r.integer('cents'),
    currency: r.stringOrNull('currency') ?? '',
  );

  final String id;

  /// The number of the credit note; a refund is named by the credit note it paid back.
  final String number;
  final DateTime day;

  /// In minor units of [currency]; a credit note is below zero.
  final int cents;
  final String currency;
}

/// One online payment and every refund, dispute and fee its provider reported.
class ReportedPayment {
  const ReportedPayment({
    required this.id,
    required this.memberId,
    required this.provider,
    required this.reference,
    required this.paidCents,
    required this.currency,
    required this.createdAt,
    this.finances = false,
    this.records = const [],
    this.creditNotes = const [],
    this.refunds = const [],
  });

  /// Reads one payment of the server's answer (`payment_adjustments_v1`).
  factory ReportedPayment.fromJson(JsonReader r) {
    final choices = r.objectOrNull('choices');
    return ReportedPayment(
      id: r.string('id'),
      memberId: r.stringOrNull('member_id') ?? '',
      provider: r.stringOrNull('provider') ?? '',
      reference: r.stringOrNull('reference') ?? '',
      paidCents: r.integer('amount_cents'),
      currency: r.stringOrNull('currency') ?? '',
      createdAt: r.dateTime('created_at'),
      finances: r.boolOr('finances', fallback: false),
      records: r.objects('records', PaymentAdjustment.fromJson),
      creditNotes: choices?.objects('credit_notes', AdjustmentDocument.fromJson) ?? const [],
      refunds: choices?.objects('refunds', AdjustmentDocument.fromJson) ?? const [],
    );
  }

  final String id;

  /// Who paid.
  final String memberId;

  /// The provider's stored word: 'paypal', 'stripe', 'mollie' or 'wero'.
  final String provider;
  final String reference;

  /// What was paid, in minor units of [currency].
  final int paidCents;
  final String currency;
  final DateTime createdAt;

  /// Whether the reader sees the finances: only then answers are read and given.
  final bool finances;

  /// The oldest first.
  final List<PaymentAdjustment> records;

  /// What an answer can name; read for one payment only.
  final List<AdjustmentDocument> creditNotes;
  final List<AdjustmentDocument> refunds;

  /// The records a person still has to say something about.
  Iterable<PaymentAdjustment> get waiting => records.where((r) => r.waits);

  /// What refunds and disputes leave of it.
  PaymentRemainder get remainder => PaymentRemainder.of(paidCents: paidCents, currency: currency, records: records);
}

/// What waits for whoever sees the finances: the payments with a record nobody has explained, or, from a server that
/// keeps no single records, the payments its provider reversed.
class WaitingReports {
  const WaitingReports(this.payments) : older = null;

  /// The answer of a server without the records.
  const WaitingReports.older(List<PaymentIntent> this.older) : payments = const [];

  final List<ReportedPayment> payments;

  /// Null from a server that keeps each record.
  final List<PaymentIntent>? older;

  /// How many wait: records, never payments; an older server knows payments only.
  int get count => older?.length ?? payments.fold(0, (n, p) => n + p.waiting.length);

  /// The days they wait since, as What needs you counts them.
  Iterable<DateTime?> get since => older?.map((p) => p.reversedAt) ?? [for (final p in payments) for (final r in p.waiting) r.day ?? r.reportedAt];
}

/// The detail with which the server refuses an answer that names a credit note or a refund the customer does not have.
const documentGoneDetail = 'document_gone';

/// What is missing before an answer can be saved.
enum StatementGap { what, creditNote, refund, sentence, owes }

/// What a person says one record was. Saying it books nothing.
class AdjustmentStatement {
  const AdjustmentStatement({this.what, this.creditNoteId, this.refundId, this.sentence = '', this.owes});

  /// Null: not chosen yet.
  final AdjustmentWhat? what;
  final String? creditNoteId;
  final String? refundId;
  final String sentence;

  /// Null: not answered yet, or not asked.
  final OwesAgain? owes;

  /// Whether the customer's debt is a question here: never for a fee of the provider.
  static bool asksOwes(PaymentAdjustment record, AdjustmentWhat? what) =>
      record.kind != AdjustmentKind.fee && what != null && what != AdjustmentWhat.fee;

  /// What is still missing for [record]; empty: it can be saved.
  Set<StatementGap> gapsFor(PaymentAdjustment record) => {
    if (what == null) StatementGap.what,
    if (what == AdjustmentWhat.creditNote && creditNoteId == null) StatementGap.creditNote,
    if (what == AdjustmentWhat.refund && refundId == null) StatementGap.refund,
    if (what == AdjustmentWhat.words && sentence.trim().isEmpty) StatementGap.sentence,
    if (asksOwes(record, what) && owes == null) StatementGap.owes,
  };
}
