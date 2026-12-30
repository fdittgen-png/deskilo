// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's provider reported about a payment afterwards, kept and answered by the rules of the server
// (payment_adjustments_v1, payment_adjustment_say_v1): the same records wait, and the same answers are refused.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/reported_payment.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show CreditNoteRefund, Invoice;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../demo_money.dart';

/// One refund, dispute or fee as the Demo keeps it, with every answer to it.
class DemoPaymentReport {
  DemoPaymentReport({
    required this.id,
    required this.intentId,
    required this.kind,
    required this.state,
    required this.reportedAt,
    this.amountCents,
    this.currency = '',
    this.day,
  });

  final String id;
  final String intentId;
  final AdjustmentKind kind;
  AdjustmentState state;
  final DateTime reportedAt;
  final int? amountCents;
  final String currency;
  final DateTime? day;

  /// How often the provider changed it between holding money and holding none.
  int turns = 0;

  /// The answers with the turn each was given in, the newest first.
  final answers = <(int, AdjustmentAnswer)>[];

  /// Whether the state takes or holds money.
  bool get _holds => switch (state) {
    AdjustmentState.open || AdjustmentState.done || AdjustmentState.lost || AdjustmentState.ended => true,
    AdjustmentState.failed || AdjustmentState.won || AdjustmentState.unknown => false,
  };

  /// Whether there is something to say of it at all.
  bool get asks => kind == AdjustmentKind.fee ? state == AdjustmentState.done : _holds;

  /// Whether a person still has to say what it was.
  bool get waits {
    final last = answers.firstOrNull;
    return asks &&
        (last == null ||
            last.$1 != turns ||
            last.$2.owes == OwesAgain.undecided ||
            (last.$2.what == AdjustmentWhat.refund && last.$2.refundId == null));
  }

  /// The provider reports it again, now as [next].
  void turnTo(AdjustmentState next) {
    final held = _holds;
    state = next;
    if (_holds != held) turns++;
  }

  /// The record as the page reads it; without the answers for whoever does not see the finances.
  PaymentAdjustment read({required bool finances}) => PaymentAdjustment(
    id: id,
    kind: kind,
    state: state,
    stateWire: state.name,
    amountCents: amountCents,
    currency: currency,
    day: day,
    reportedAt: reportedAt,
    holds: kind != AdjustmentKind.fee && _holds,
    waits: finances && waits,
    answers: finances ? [for (final (turn, a) in answers) _turned(a, turn != turns)] : const [],
  );

  /// [a], with whether the provider turned the record after it.
  static AdjustmentAnswer _turned(AdjustmentAnswer a, bool before) => AdjustmentAnswer(
    what: a.what,
    saidAt: a.saidAt,
    owes: a.owes,
    sentence: a.sentence,
    saidByMemberId: a.saidByMemberId,
    beforeTurn: before,
    creditNoteId: a.creditNoteId,
    creditNoteNumber: a.creditNoteNumber,
    refundId: a.refundId,
    refundCents: a.refundCents,
    refundPaidAt: a.refundPaidAt,
  );
}

/// The reads and the write of the records, over the store of one space.
class DemoPaymentReports {
  DemoPaymentReports(this._m);

  final DemoMoney _m;

  /// The records of [p]. A payment reversed before single records were kept has one, without an amount.
  List<DemoPaymentReport> _of(PaymentIntent p) {
    final kept = _m.paymentReports.where((r) => r.intentId == p.id).toList();
    if (kept.isEmpty && p.state == PaymentIntentStatus.reversed) {
      final whole = DemoPaymentReport(
        id: 'report-${p.id}',
        intentId: p.id,
        kind: p.reversalReason.toLowerCase().contains('refund') ? AdjustmentKind.refund : AdjustmentKind.dispute,
        state: p.reversalReason.toLowerCase().contains('refund') ? AdjustmentState.done : AdjustmentState.open,
        reportedAt: p.reversedAt ?? p.createdAt,
      );
      if (p.reversalReviewedAt case final at?) {
        whole.answers.add((0, AdjustmentAnswer(what: AdjustmentWhat.earlierApp, saidAt: at)));
      }
      _m.paymentReports.add(whole);
      kept.add(whole);
    }
    return kept..sort((a, b) => (a.day ?? a.reportedAt).compareTo(b.day ?? b.reportedAt));
  }

  /// Whether the reader sees the finances of [workspaceId].
  bool _finances(String workspaceId) => _m.functions?.answersForPayments(workspaceId) ?? true;

  /// Refuses whoever may not answer for the payments of [workspaceId].
  void _require(String workspaceId) => _m.functions?.requirePayments(workspaceId);

  /// The credit notes and the paid refunds of the customer of [p].
  ({List<AdjustmentDocument> notes, List<AdjustmentDocument> refunds}) _choices(PaymentIntent p) {
    final notes = [
      for (final i in _m.invoices)
        if (i.memberId == p.memberId && i.creditOfInvoiceId != null && !i.isVoided) i,
    ];
    AdjustmentDocument named(String id, Invoice note, DateTime day, int cents) =>
        AdjustmentDocument(id: id, number: note.number, day: day, cents: cents, currency: note.currency);
    return (
      notes: [for (final n in notes) named(n.id, n, n.issuedAt, n.totalCents)],
      refunds: [
        for (final n in notes)
          for (final r in _m.creditNoteRefundsStore[n.id] ?? const <CreditNoteRefund>[])
            if (!r.pending) named(r.id, n, r.paidAt, r.amountCents),
      ],
    );
  }

  /// [p] with its records, as the page or the list reads it.
  ReportedPayment _read(PaymentIntent p, {required bool finances, bool one = false}) {
    final choices = one && finances ? _choices(p) : null;
    return ReportedPayment(
      id: p.id,
      memberId: p.memberId,
      provider: p.provider,
      reference: p.reference,
      paidCents: p.amountCents,
      currency: p.currency.isEmpty ? _m.invoiceCommands.currency : p.currency,
      createdAt: p.createdAt,
      finances: finances,
      records: [for (final r in _of(p)) r.read(finances: finances)],
      creditNotes: choices?.notes ?? const [],
      refunds: choices?.refunds ?? const [],
    );
  }

  /// Every payment with a record, the newest report first.
  List<ReportedPayment> all(String workspaceId) {
    final finances = _finances(workspaceId);
    final own = _m.functions?.myMemberId;
    return [for (final p in _m.paymentIntents) if (finances || p.memberId == own) _read(p, finances: finances)]
      ..removeWhere((p) => p.records.isEmpty)
      ..sort((a, b) => b.records.last.reportedAt.compareTo(a.records.last.reportedAt));
  }

  /// One payment, or null for an unknown one and for that of another customer.
  ReportedPayment? one(String workspaceId, String intentId) {
    final p = _m.paymentIntents.where((p) => p.id == intentId).firstOrNull;
    final finances = _finances(workspaceId);
    if (p == null || !finances && p.memberId != _m.functions?.myMemberId) return null;
    return _read(p, finances: finances, one: true);
  }

  /// Whether [a] says what [b] says.
  static bool _same(AdjustmentAnswer a, AdjustmentAnswer b) =>
      (a.what, a.owes, a.sentence, a.creditNoteId, a.refundId) ==
      (b.what, b.owes, b.sentence, b.creditNoteId, b.refundId);

  /// Says what a record was, refused as the server refuses it.
  ReportedPayment say(PaymentAdjustment seen, AdjustmentStatement said) {
    // a record of the Demo belongs to the one business of this store
    _require('ws-1');
    final record = _m.paymentReports.where((r) => r.id == seen.id).firstOrNull;
    if (record == null) {
      throw const PostgrestException(message: 'not allowed to answer for this payment', code: DkCode.dkn01);
    }
    if (record.state.name != seen.stateWire) {
      throw const PostgrestException(message: 'the provider changed this record meanwhile', code: DkCode.dkw02);
    }
    final payment = _m.paymentIntents.firstWhere((p) => p.id == record.intentId);
    final choices = _choices(payment);
    final what = said.what;
    final note = choices.notes.where((n) => n.id == said.creditNoteId).firstOrNull;
    final refund = choices.refunds.where((n) => n.id == said.refundId).firstOrNull;
    if (!record.asks ||
        said.gapsFor(seen).isNotEmpty) {
      throw const PostgrestException(message: 'this answer does not fit the record', code: DkCode.dk409);
    }
    if ((what == AdjustmentWhat.creditNote && note == null) || (what == AdjustmentWhat.refund && refund == null)) {
      throw const PostgrestException(
        message: 'the customer has no such document',
        code: DkCode.dk409,
        details: documentGoneDetail,
      );
    }
    final answer = AdjustmentAnswer(
      what: what!,
      saidAt: _m.clock(),
      owes: AdjustmentStatement.asksOwes(seen, what) ? said.owes : null,
      sentence: what == AdjustmentWhat.words ? said.sentence.trim() : '',
      creditNoteId: what == AdjustmentWhat.creditNote ? note!.id : null,
      creditNoteNumber: what == AdjustmentWhat.creditNote ? note!.number : '',
      refundId: what == AdjustmentWhat.refund ? refund!.id : null,
      refundCents: what == AdjustmentWhat.refund ? refund!.cents : null,
      refundPaidAt: what == AdjustmentWhat.refund ? refund!.day : null,
    );
    // the same answer again, after one that got lost on its way back, adds nothing
    if (record.answers.firstOrNull case (final turns, final last)? when turns == record.turns && _same(last, answer)) {
      return _read(payment, finances: true, one: true);
    }
    record.answers.insert(0, (record.turns, answer));
    // released apps read the mark on the payment itself
    final i = _m.paymentIntents.indexOf(payment);
    final open = _of(payment).any((r) => r.kind != AdjustmentKind.fee && r.waits);
    if (payment.state == PaymentIntentStatus.reversed && !open) {
      _m.paymentIntents[i] = payment.reviewedAt(_m.clock());
    }
    return _read(_m.paymentIntents[i], finances: true, one: true);
  }

  /// The mark of an earlier app: every record of [intentId] that waits was looked at, and nobody said what it was.
  void lookedAt(String intentId) {
    final p = _m.paymentIntents.firstWhere((p) => p.id == intentId);
    for (final r in _of(p).where((r) => r.waits)) {
      r.answers.insert(0, (r.turns, AdjustmentAnswer(what: AdjustmentWhat.earlierApp, saidAt: _m.clock())));
    }
  }
}
