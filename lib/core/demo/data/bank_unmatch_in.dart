// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 (0650, 0657-0660) -- the Demo's undoing of a bank match of money in: the
// same refusals, in the same order, as `unmatch_bank_line_in_v1`, and the
// same effect when none applies. The payment's part of the match goes (the
// whole match when it was the last payment), the payment credit stays, the
// undoing is a record on the timeline and is not a payment.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/events/domain/workspace_event.dart';
import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import 'demo_bank_domain.dart';
import 'demo_money.dart';
import 'money/demo_payment_apply.dart';

/// A match undone, as the server records it.
typedef DemoUnmatch = ({
  String lineId,
  String invoiceId,
  String paymentId,
  String reason,
});

/// What an undoing acts on: the match, the payment undone (its row) and the
/// payments that remain, oldest first.
typedef DemoUnmatchTarget = ({
  Invoice invoice,
  InvoiceMatch match,
  LedgerEntry payment,
  InvoiceMatch row,
  List<InvoiceMatch> rest,
});

/// A refusal carrying the server's code, so the screens word it as they do.
PostgrestException _refusal(String code, String message) =>
    PostgrestException(message: message, code: code);

/// The right that matches a payment is the right that undoes the match.
void demoRequireIssueRight({required bool allowed}) {
  if (!allowed) throw _refusal(PgCode.insufficientPrivilege, 'issuing invoices is not allowed');
}

/// Whether a request, answered before on [answeredLine] (null: never), is sent again for [lineId] and so changes
/// nothing; refused when its id was used for another line.
bool demoUnmatchIsReplay(String? answeredLine, String lineId) {
  if (answeredLine != null && answeredLine != lineId) _reused();
  return answeredLine != null;
}

/// #2380 (0657) — after a bank line matched [invoiceId], keeps the payment's
/// own row as invoice_match_payments does: [before] is the match that stood
/// (null for the first payment), a standing match without rows being its one
/// earlier payment. The new row is what the aggregate grew by. A further
/// payment whose row is there already, because the match itself kept it, adds
/// none; nor does one that waits for its approval, whose row is there while the
/// match stands as it was. The payment counts from [day]; without one from the
/// day of the match.
void demoRecordMatchPayment(
  DemoMoney money,
  String invoiceId,
  InvoiceMatch? before, {
  DateTime? day,
}) {
  final after = money.invoiceMatchesStore[invoiceId]!;
  if (identical(after, before)) return;
  final kept = money.invoiceMatchPaymentsStore[invoiceId]?.fold<int>(0, (sum, r) => sum + r.paidCents);
  if (before != null && kept == after.paidCents) return;
  final row = after.copyWith(
    paidCents: after.paidCents - (before?.paidCents ?? 0),
    matchedAt: day ?? after.matchedAt,
  );
  final rows = money.invoiceMatchPaymentsStore;
  rows[invoiceId] = [
    if (before != null) ...(rows[invoiceId] ?? [before]),
    row,
  ];
}

/// The payment undone and the payments that remain (oldest first), or the
/// refusal the server would answer: DKB05 when the rows do not add up to
/// the match, DKB07 when the first payment would go before a later one.
({InvoiceMatch row, List<InvoiceMatch> rest}) _paymentRows(
  DemoMoney money,
  String invoiceId,
  InvoiceMatch match,
  String paymentId,
) {
  // A match seeded without its payment rows is its one payment.
  final rows = money.invoiceMatchPaymentsStore[invoiceId] ?? [match];
  final row = rows.where((r) => r.paymentLedgerId == paymentId).firstOrNull;
  if (row == null ||
      rows.fold<int>(0, (sum, r) => sum + r.paidCents) != match.paidCents) {
    throw _refusal(
      DkCode.dkb05,
      'the payments of this invoice do not add up to its match',
    );
  }
  final rest = [
    for (final r in rows)
      if (!identical(r, row)) r,
  ];
  // 0660 — the first payment goes last.
  if (identical(row, rows.first) && rest.isNotEmpty) {
    throw _refusal(DkCode.dkb07, 'undo the later payments of this invoice first');
  }
  return (row: row, rest: rest);
}

/// Whether books closed [through] a day are closed on the day of [at], whatever time zone each is told in.
bool demoBooksClosedOn(DateTime at, DateTime? through) =>
    through != null &&
    !DateTime.utc(at.year, at.month, at.day).isAfter(DateTime.utc(through.year, through.month, through.day));

/// The match [line] holds, or the refusal the server would answer.
DemoUnmatchTarget demoUnmatchTarget({
  required DemoMoney money,
  required StoredBankLine line,
  required String? paymentId,
  required DateTime? closedThrough,
}) {
  if (!line.isMoneyIn) {
    throw _refusal(
      DkCode.dkb02,
      'money out settles no invoice: undo its reconciliation',
    );
  }
  return demoUnmatchPart(money: money, invoiceId: line.invoiceId, paymentId: paymentId, closedThrough: closedThrough);
}

/// What payment [paymentId] paid on [invoiceId], or the refusal the server
/// would answer: the checks both undoings share, of a whole line and of one
/// part (bank_line_unmatch_part).
DemoUnmatchTarget demoUnmatchPart({
  required DemoMoney money,
  required String? invoiceId,
  required String? paymentId,
  required DateTime? closedThrough,
}) {
  final match = invoiceId == null ? null : money.invoiceMatchesStore[invoiceId];
  if (invoiceId == null || paymentId == null || match == null) {
    throw _refusal(DkCode.dkb01, 'this movement settles no invoice');
  }
  if (match.pending) {
    throw _refusal(
      DkCode.dkb01,
      'this match awaits its validation: reject it there',
    );
  }
  final invoice = money.invoices.firstWhere((i) => i.id == invoiceId);
  final payment = money.ledger.firstWhere((e) => e.id == paymentId);
  if (match.settles == MatchResolution.overCreditNote ||
      match.writeoffAt != null ||
      invoice.settledByInvoiceId != null ||
      money.invoices.any((i) => i.settledByInvoiceId == invoiceId)) {
    throw _refusal(
      DkCode.dkb04,
      'this match did more than link a payment: it cannot be undone here',
    );
  }
  final (:row, :rest) = _paymentRows(money, invoiceId, match, paymentId);
  bool closed(DateTime at) => demoBooksClosedOn(at, closedThrough);
  // A payment that stays in a closed month does not hold a later one: it counted there already.
  if (closed(row.matchedAt) || closed(match.matchedAt)) {
    throw _refusal(
      DkCode.dkb06,
      'this payment is dated inside a closed period of the books',
    );
  }
  return (
    invoice: invoice,
    match: match,
    payment: payment,
    row: row,
    rest: rest,
  );
}

/// The match goes, the credit stays, the undoing is put on the timeline.
void demoApplyUnmatch(
  DemoMoney money,
  DemoUnmatchTarget target,
  String actorMemberId,
  DateTime today, {
  required String reason,
}) {
  final invoice = target.invoice;
  final rest = target.rest;
  if (rest.isEmpty) {
    money.invoiceMatchesStore.remove(invoice.id);
    money.invoiceMatchPaymentsStore.remove(invoice.id);
  } else {
    // What the remaining payments make the match: their sum, and the
    // latest one's link, note and date; below the total, a part payment.
    final latest = rest.reduce((a, b) => b.matchedAt.isBefore(a.matchedAt) ? a : b);
    final paid = target.match.paidCents - target.row.paidCents;
    money.invoiceMatchPaymentsStore[invoice.id] = rest;
    money.invoiceMatchesStore[invoice.id] = target.match.copyWith(
      paidCents: paid,
      resolution: paid < invoice.totalCents
          ? MatchResolution.underAccepted.wire
          : latest.resolution,
      note: latest.note.isEmpty ? reason : latest.note,
      paymentLedgerId: latest.paymentLedgerId,
      matchedAt: latest.matchedAt,
      byName: latest.byName,
    );
  }
  // #3671 — the payment is free again only when no row for it remains; a
  // part another invoice holds stays used.
  final paymentId = target.payment.id;
  final stillHeld = money.invoiceMatchPaymentsStore.entries.any(
    (e) => e.value.any((r) => r.paymentLedgerId == paymentId),
  ) ||
      money.invoiceMatchesStore.entries.any(
        (e) =>
            e.key != invoice.id &&
            e.value.paymentLedgerId == paymentId &&
            money.invoiceMatchPaymentsStore[e.key] == null,
      ) ||
      rest.any((r) => r.paymentLedgerId == paymentId);
  if (stillHeld) {
    final left = (money.usedPaymentCents[paymentId] ?? 0) - target.row.paidCents;
    money.usedPaymentCents[paymentId] = left > 0 ? left : 0;
  } else {
    money.usedPaymentCents.remove(paymentId);
  }
  final events = money.eventRepository;
  if (events == null) return;
  events.events.add(
    WorkspaceEvent(
      id: 'invrev-${events.events.length + 1}',
      workspaceId: invoice.workspaceId,
      type: EventType.invoicePaymentReversed,
      action: EventAction.created,
      actorMemberId: actorMemberId,
      // The acting staff member, never the invoice's member: the subject
      // reads the events about them, and the reason must not reach the payer.
      subjectMemberId: actorMemberId,
      payload: {
        'invoice_id': invoice.id,
        'number': invoice.number,
        'payment_ledger_id': target.payment.id,
        'amount_cents': target.row.paidCents,
        'resolution': target.row.resolution,
      },
      status: EventStatus.applied,
      createdAt: today,
    ),
  );
}

// BK1 of #5136 -- below, the Demo's two more ends of a bank line, by the server's
// rules (attach_bank_line_payment_v1 and its undo in unmatch_bank_line_in_v1,
// reconcile_bank_line_refund_v1, unreconcile_bank_line_refund_v1): money in is
// attached to a payment a customer declared and the business confirmed, of
// its amount and currency, held by no other line (#5213); money out is the
// refund paid on a credit note refunded for its amount (#5204). Neither
// records anything new: the payment already settled its invoices, the refund
// is already recorded. Each is undone with a reason. Every refusal is the
// server's.
/// One link of a line, by request id: the line, and the payment or credit note it names.
typedef DemoBankLink = ({String lineId, String? paymentId, String? invoiceId, String? refundId});

/// The refusal of a request id used for another line.
Never _reused() => throw _refusal(DkCode.dkg30, 'this request id was already used for a different request');

/// The commands of BK1 over the Demo's bank repository.
mixin DemoBankLineLinks implements BankStatementRepository {
  DemoMoney get money;
  Map<String, List<String>> get furtherPayments;
  StoredBankLine lineOf(String lineId);
  bool Function() get mayUnmatch;
  Iterable<StoredBankLine> get allLines;
  BankLineStatus setLine(
    String lineId,
    BankLineStatus status, {
    ({String? id, String? number})? invoice,
    ({String? memberId})? payment,
    bool? billPayment,
    ({PayoutCandidate? payout, BankSetAside? setAside})? end,
  });

  /// [change] applied to the line [lineId]; its new status.
  BankLineStatus changeLine(String lineId, StoredBankLine Function(StoredBankLine line) change);

  /// The payments customers declared and the business confirmed, with their currency.
  final declaredPayments = <({DeclaredPayment payment, String currency})>[];

  /// The lines attached or reconciled, and those undone, by request id.
  final links = <String, DemoBankLink>{};
  final unlinks = <String, ({String lineId, String reason})>{};

  /// The declared payments of [line]'s amount and currency that no line holds.
  List<DeclaredPayment> declaredCandidatesOf(StoredBankLine line) {
    final held = {for (final l in allLines) ?l.declaredPayment?.id};
    return [
      for (final d in declaredPayments)
        if (d.currency == line.currency && d.payment.amountCents == line.amountCents && !held.contains(d.payment.id))
          d.payment,
    ];
  }

  /// The confirmed refunds of [line]'s amount (money out) that no line paid back yet: each recorded part of a credit
  /// note that moved money, and what a credit note paid back before parts were recorded.
  List<RefundCandidate> refundCandidatesOf(StoredBankLine line) => [
    for (final note in money.invoices)
      if (note.totalCents < 0 && !note.isVoided && note.currency == line.currency)
        if (money.invoiceMatchesStore[note.id] case final m?
            when m.settles == MatchResolution.refunded && !m.pending)
          ..._freeRefunds(note, m, -line.amountCents),
  ];

  /// What [note], paid back by [match], offers to a movement of [cents].
  List<RefundCandidate> _freeRefunds(Invoice note, InvoiceMatch match, int cents) {
    final refunds = [for (final l in allLines) if (l.isRefund) l];
    final held = {for (final l in refunds) ?l.refund?.refundId};
    final whole = refunds.any((l) => l.invoiceId == note.id && l.refund?.refundId == null);
    final parts = [
      for (final r in money.creditNoteRefundsStore[note.id] ?? const <CreditNoteRefund>[])
        if (!r.pending) r,
    ];
    final unrecorded = match.paidCents - parts.fold<int>(0, (sum, r) => sum + r.amountCents);
    RefundCandidate offer(DateTime on, {String? refundId}) => RefundCandidate(
      invoiceId: note.id,
      number: note.number,
      customer: note.memberName,
      amountCents: cents,
      refundedOn: DateTime.utc(on.year, on.month, on.day),
      refundId: refundId,
      leftCents: refundId == null ? null : demoRefundDue(money, note),
    );
    // a line that names no part of fully recorded parts paid them together
    if (whole && unrecorded == 0) return const [];
    return [
      for (final r in parts)
        if (!r.keptAsCredit && r.amountCents == cents && !held.contains(r.id)) offer(r.paidAt, refundId: r.id),
      if (!whole && unrecorded == cents) offer(match.matchedAt),
    ];
  }

  /// [line] with what stays to pay back now on the credit note it names; every other line as it is.
  StoredBankLine withRefundLeft(StoredBankLine line) {
    final part = line.refund;
    final note = money.invoices.where((i) => i.id == line.invoiceId).firstOrNull;
    if (!line.isRefund || part == null || note == null) return line;
    return line.copyWith(refunded: (part: BankRefundPart(
      amountCents: part.amountCents,
      refundId: part.refundId,
      refundedOn: part.refundedOn,
      leftCents: demoRefundDue(money, note),
    )));
  }

  /// The answer to a request already answered; null for a new one.
  BankLineStatus? _replayed(String requestId, DemoBankLink asked) {
    final done = links[requestId];
    if (done == null) return null;
    // a request that named no part is the same request, whichever part it was given
    final same = asked.refundId == null
        ? done.lineId == asked.lineId && done.paymentId == asked.paymentId && done.invoiceId == asked.invoiceId
        : done == asked;
    if (!same) throw _refusal(DkCode.dkg30, 'this request id was already used for a different request');
    return lineOf(asked.lineId).status;
  }

  void _requireOpen(StoredBankLine line) {
    if (line.status == BankLineStatus.review || line.status == BankLineStatus.duplicate) {
      throw _refusal(DkCode.dkb02, 'review this movement first');
    }
    if (line.status != BankLineStatus.open || line.booked.entries.isNotEmpty) {
      throw _refusal(DkCode.dkb01, 'this movement is not open');
    }
  }

  @override
  Future<BankLineStatus?> attachDeclared(
    String lineId, {
    required String paymentLedgerId,
    required String requestId,
  }) async {
    demoRequireIssueRight(allowed: mayUnmatch());
    final asked = (lineId: lineId, paymentId: paymentLedgerId, invoiceId: null, refundId: null);
    if (_replayed(requestId, asked) case final s?) return s;
    final line = lineOf(lineId);
    if (!line.isMoneyIn) throw _refusal(DkCode.dkb02, 'money out is no customer\'s payment');
    _requireOpen(line);
    final declared = declaredPayments.where((d) => d.payment.id == paymentLedgerId).firstOrNull;
    if (declared == null || declared.currency != line.currency || declared.payment.amountCents != line.amountCents) {
      throw _refusal(DkCode.dkb02, 'the declared payment and the movement differ');
    }
    if (allLines.any((l) => l.declaredPayment?.id == paymentLedgerId)) {
      throw _refusal(DkCode.dkb01, 'this payment is already held by another movement');
    }
    links[requestId] = asked;
    // The declaration settled its invoices when it was accepted: the line reads matched.
    return changeLine(lineId, (l) => l.copyWith(status: BankLineStatus.matched, declared: (payment: declared.payment)));
  }

  /// The undo of [attachDeclared] for [reason]: the line is open again, the payment keeps its invoices.
  BankLineStatus detach(String lineId, String reason, String requestId) {
    if (unlinks[requestId] case final done?) {
      if (done.lineId != lineId) _reused();
      return lineOf(lineId).status;
    }
    if (reason.trim().isEmpty) throw _refusal(DkCode.dkb02, 'state why the movement is detached');
    if (lineOf(lineId).declaredPayment == null) throw _refusal(DkCode.dkb01, 'this movement is attached to nothing');
    if (furtherPayments[lineId]?.isNotEmpty ?? false) {
      throw _refusal(DkCode.dkb04, 'another customer\'s payment stands beside this one: undo that first');
    }
    unlinks[requestId] = (lineId: lineId, reason: reason.trim());
    return changeLine(lineId, (l) => l.copyWith(status: BankLineStatus.open, declared: (payment: null)));
  }

  @override
  Future<BankLineStatus?> reconcileRefund(
    String lineId, {
    required String invoiceId,
    required String requestId,
    String? refundId,
  }) async {
    final asked = (lineId: lineId, paymentId: null, invoiceId: invoiceId, refundId: refundId);
    if (_replayed(requestId, asked) case final s?) return s;
    final line = lineOf(lineId);
    if (line.isMoneyIn) throw _refusal(DkCode.dkb02, 'money in pays back no refund');
    _requireOpen(line);
    final free = [
      for (final r in refundCandidatesOf(line))
        if (r.invoiceId == invoiceId && (refundId == null || r.refundId == refundId)) r,
    ];
    if (free.isEmpty) {
      final held = allLines.any((l) =>
          l.isRefund && l.invoiceId == invoiceId &&
          (refundId == null
              ? l.refund?.refundId == null || l.amountCents == line.amountCents
              : l.refund?.refundId == refundId));
      if (held) throw _refusal(DkCode.dkb01, 'this refund was paid by another movement');
      throw _refusal(DkCode.dkb02, 'this credit note was not refunded for this amount');
    }
    if (free.length > 1) throw _refusal(DkCode.dkb02, 'several parts of this credit note have this amount');
    final refund = free.single;
    links[requestId] = (lineId: lineId, paymentId: null, invoiceId: invoiceId, refundId: refund.refundId);
    changeLine(lineId, (l) => l.copyWith(refunded: (part: BankRefundPart(
      amountCents: refund.amountCents,
      refundId: refund.refundId,
      refundedOn: refund.refundedOn,
    ))));
    return setLine(lineId, BankLineStatus.reconciled, invoice: (id: refund.invoiceId, number: refund.number));
  }

  @override
  Future<BankLineStatus?> unreconcileRefund(String lineId, {required String reason, required String requestId}) async {
    if (unlinks[requestId] case final done?) {
      if (done.lineId != lineId) _reused();
      return lineOf(lineId).status;
    }
    if (reason.trim().isEmpty) throw _refusal(DkCode.dkb02, 'state why the movement is reopened');
    if (!lineOf(lineId).isRefund) throw _refusal(DkCode.dkb01, 'this movement paid back no refund');
    unlinks[requestId] = (lineId: lineId, reason: reason.trim());
    changeLine(lineId, (l) => l.copyWith(refunded: (part: null)));
    return setLine(lineId, BankLineStatus.open, invoice: (id: null, number: null));
  }
}

// #5202 -- the Demo's payments out of a movement out, by the server's rules
// (reconcile_bank_line_out_v1, unreconcile_bank_line_out_v1 and
// pay_bill_from_bank_line_v1 of 1208): a movement carries payments up to its
// amount, reads reconciled once nothing is left and open otherwise, and its
// undo names the payment it unlinks (none named: its only one). #5201 -- the
// bill recorded from a debit, as the line reads it.
/// A payment reported as made, with its currency, as a movement out may reconcile it.
typedef DemoReportedPayment = ({OutgoingCandidate payment, String currency});

/// One payment a movement out carries: a reported payment it reconciled, or (null) a bill's payment.
typedef DemoLinePart = ({BankLinePayment payment, DemoReportedPayment? reported});

/// The bookkeeping of the payments each movement out carries.
mixin DemoBankLineParts {
  StoredBankLine lineOf(String lineId);
  BankLineStatus changeLine(String lineId, StoredBankLine Function(StoredBankLine line) change);

  /// #5201 -- the live bill recorded from [lineId], wired by the space.
  BankLineBill? Function(String lineId) billOfLine = (_) => null;

  /// The payments each movement out carries, first one first.
  final lineParts = <String, List<DemoLinePart>>{};

  /// [lineId] carries [payment] too; refused when more than what is left.
  BankLineStatus mapPart(String lineId, BankLinePayment payment, {DemoReportedPayment? reported}) {
    final line = lineOf(lineId);
    if (line.isMoneyIn || line.status != BankLineStatus.open || line.leftCents <= 0) {
      throw const PostgrestException(message: 'this movement already reconciles a payment', code: DkCode.dkb01);
    }
    if (payment.amountCents > line.leftCents) {
      throw const PostgrestException(
        message: 'the payment and the movement differ in amount or currency',
        code: DkCode.dkb02,
      );
    }
    (lineParts[lineId] ??= []).add((payment: payment, reported: reported));
    return refreshParts(lineId);
  }

  /// The payment [paymentId] (null: the only one) [lineId] lets go.
  DemoLinePart takePart(String lineId, String? paymentId) {
    final parts = lineParts[lineId] ?? const <DemoLinePart>[];
    if (parts.isEmpty) {
      throw const PostgrestException(message: 'this movement reconciles no payment', code: DkCode.dkb01);
    }
    if (paymentId == null && parts.length > 1) {
      throw const PostgrestException(
        message: 'this movement carries several payments: name the one to unlink',
        code: DkCode.dkb02,
      );
    }
    final part = paymentId == null ? parts.single : parts.where((p) => p.payment.id == paymentId).firstOrNull;
    if (part == null) {
      throw const PostgrestException(message: 'this movement does not carry that payment', code: DkCode.dkb02);
    }
    return part;
  }

  /// [lineId] no longer carries [part]; answers where the line stands.
  BankLineStatus dropPart(String lineId, DemoLinePart part) {
    lineParts[lineId]?.remove(part);
    return refreshParts(lineId);
  }

  /// [lineId] as its payments and its cost make it: reconciled once nothing is left.
  BankLineStatus refreshParts(String lineId) {
    final parts = lineParts[lineId] ?? const <DemoLinePart>[];
    final line = lineOf(lineId);
    final paid = parts.fold<int>(0, (sum, p) => sum + p.payment.amountCents);
    final left = -line.amountCents - line.booked.takenCents - paid;
    final carries = parts.isNotEmpty || line.booked.entries.isNotEmpty;
    return changeLine(
      lineId,
      (l) => l.copyWith(
        status: carries && left == 0 ? BankLineStatus.reconciled : BankLineStatus.open,
        billPayment: parts.firstOrNull?.payment.billPayment ?? false,
        outgoingCandidates: const [],
        billCandidates: const [],
        parts: (remaining: left, payments: [for (final p in parts) p.payment]),
      ),
    );
  }

  /// The money-out [line] with the bill recorded from it.
  StoredBankLine withLineBill(StoredBankLine line) =>
      line.isMoneyIn ? line : line.copyWith(bill: (bill: billOfLine(line.id)));
}
