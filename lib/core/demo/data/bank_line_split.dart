// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A movement of the Demo's bank given to invoices of one customer or of several, and the undoing of one part, by the
// rules of allocate_bank_line_v1 and unallocate_bank_line_v1: the same refusals in the same order, all parts or none,
// each customer's own payment used before the credits made from it, and one ledger credit for each customer.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../codes/dk_code.dart';
import 'bank_line_receipts.dart';
import 'bank_unmatch_in.dart';
import 'demo_bank_domain.dart';
import 'money/demo_payment_apply.dart' show demoStillDue;

/// What one customer pays their [parts] with: the credits of the movement that are [free], and [fresh] cents of a
/// payment still to book.
typedef _Share = ({String memberId, List<BankSplitPart> parts, List<({String id, int cents})> free, int fresh});

/// The giving of a movement to invoices and the undoing of one part, over the Demo's bank repository.
mixin DemoBankLineSplit on DemoBankLineReceipts {
  Map<String, DemoUnmatch> get unmatches;
  bool Function() get mayUnmatch;

  /// False for a movement someone else settled meanwhile: a test sets it.
  bool Function(String lineId) get mayMatch;
  String Function() get actingMemberId;

  /// The requests answered: what each asked and the status it answered.
  final splits = <String, ({String content, BankLineStatus status})>{};

  /// What request [requestId] answered first, or null for a new one; an id used for other content is refused.
  BankLineStatus? _answered(String requestId, String content) {
    final done = splits[requestId];
    if (done == null) return null;
    if (done.content != content) {
      demoBankRefuse(DkCode.dkg30, 'this request id was already used for a different request');
    }
    return done.status;
  }

  @override
  Future<BankLineStatus?> allocateLine(
    String lineId, {
    required List<BankSplitPart> parts,
    required String note,
    required String requestId,
  }) async {
    demoRequireIssueRight(allowed: mayUnmatch() && knowsLine(lineId));
    _requireParts(parts);
    final said = note.trim();
    final content = 'split $lineId $parts $said';
    if (_answered(requestId, content) case final status?) return status;
    final line = lineOf(lineId);
    if (!mayMatch(lineId)) throw StateError('this movement already settles an invoice');
    _requireFree(line);
    final credits = creditsOf(line);
    _judge(line, parts, credits);
    final shares = _sharesOf(line, parts, credits);

    String? named;
    await allOrNone(lineId, () async {
      final whole = shares.length == 1 && credits.isEmpty && !isSpread(line);
      final fresh = [for (final s in shares) if (s.fresh > 0) (memberId: s.memberId, cents: s.fresh)];
      final booked = whole ? [bookReceipt(line, shares.single.memberId)] : bookShares(line, fresh);
      final receipt = receiptsOf(line).first;
      final entry = money.ledger.where((e) => e.id == receipt).firstOrNull;
      final why = [said, entry?.description ?? '', '${line.valueDate}'].firstWhere((s) => s.isNotEmpty);
      for (final share in shares) {
        final free = [...share.free, if (share.fresh > 0) (id: booked.removeAt(0), cents: share.fresh)];
        named = await _payAll(share.parts, free, receipt, why) ?? named;
      }
    });
    // The one invoice older apps read is the last the first payment itself pays; an attached line keeps none.
    final last = line.declaredPayment == null ? money.invoices.where((i) => i.id == named).firstOrNull : null;
    final status = setLine(
      lineId,
      standingOf(line),
      invoice: last == null ? null : (id: last.id, number: last.number),
    );
    splits[requestId] = (content: content, status: status);
    return status;
  }

  /// Refuses [parts] that make no split, whatever the movement is.
  void _requireParts(List<BankSplitPart> parts) {
    if (parts.isEmpty) demoBankRefuse(DkCode.dkb02, 'no invoice to pay');
    if (parts.any((p) => p.amountCents <= 0)) demoBankRefuse(DkCode.dkb02, 'each part is a positive amount');
    if ({for (final p in parts) p.invoiceId}.length < parts.length) {
      demoBankRefuse(DkCode.dkb02, 'an invoice appears twice');
    }
  }

  /// Pays the [parts] in order from what is [free], each credit used up before the next; the last invoice the
  /// [receipt] itself paid, or null when only its credits did.
  Future<String?> _payAll(
    List<BankSplitPart> parts,
    List<({String id, int cents})> free,
    String receipt,
    String note,
  ) async {
    String? named;
    for (final part in parts) {
      var rest = part.amountCents;
      while (rest > 0) {
        final source = free.first;
        final take = rest < source.cents ? rest : source.cents;
        await _pay(part.invoiceId, source.id, take, note);
        rest -= take;
        free[0] = (id: source.id, cents: source.cents - take);
        if (free.first.cents == 0) free.removeAt(0);
        if (source.id == receipt) named = part.invoiceId;
      }
    }
    return named;
  }

  /// One part of [cents] on [invoiceId] from ledger credit [creditId], through the Demo's own match.
  Future<void> _pay(String invoiceId, String creditId, int cents, String note) async {
    final before = money.invoiceMatchesStore[invoiceId];
    final due = demoStillDue(money, money.invoices.firstWhere((i) => i.id == invoiceId));
    await money.invoiceCommands.matchInvoice(
      invoiceId: invoiceId,
      paymentLedgerId: creditId,
      resolution: cents == due ? MatchResolution.exact : MatchResolution.underAccepted,
      note: note,
      amountCents: cents,
    );
    demoRecordMatchPayment(money, invoiceId, before);
  }

  /// Refuses a [line] that can pay nothing now.
  void _requireFree(StoredBankLine line) {
    if (line.supplierMoney.refunds.isNotEmpty) {
      demoBankRefuse(DkCode.dkb01, 'this movement carries the refund of a supplier: undo that first');
    }
    if (line.tillMoney.carries) {
      demoBankRefuse(DkCode.dkb01, 'this movement carries money brought from the till: undo that first');
    }
    if (!line.isMoneyIn) demoBankRefuse(DkCode.dkb02, 'money out settles no invoice');
    if (receiptsOf(line).isEmpty && line.status == BankLineStatus.matched) {
      demoBankRefuse(DkCode.dkb01, 'this movement is booked as an income: undo that first');
    }
    switch (line.status) {
      case BankLineStatus.review || BankLineStatus.duplicate:
        demoBankRefuse(DkCode.dkb02, 'this movement is to review, or a duplicate: it settles nothing');
      case BankLineStatus.open || BankLineStatus.recorded || BankLineStatus.matched:
        return;
      case BankLineStatus.pending:
        demoBankRefuse(DkCode.dkb01, 'a match of this movement awaits its validation: decide it there first');
      default:
        demoBankRefuse(DkCode.dkb01, 'this movement was decided meanwhile: reopen it first');
    }
  }

  /// Refuses the first of the [parts] that does not fit; [credits] is what the money of [line] is. A movement recorded
  /// whole for one customer has nothing left for another: the refusal names whose it is.
  void _judge(StoredBankLine line, List<BankSplitPart> parts, List<DemoReceiptCredit> credits) {
    final owner = credits.isEmpty || isSpread(line) ? null : _customerOf(credits.first.id);
    for (final part in parts) {
      final invoice = money.invoices.where((i) => i.id == part.invoiceId).firstOrNull;
      if (invoice == null) demoBankRefuse(DkCode.dkb02, 'unknown invoice');
      if (invoice.currency != line.currency) {
        demoBankRefuse(DkCode.dkb02, 'the invoice is in another currency than the movement');
      }
      if (owner != null && invoice.memberId != owner) {
        demoBankRefuse(
          DkCode.dkb04,
          'this payment is recorded for another customer: take it back first',
          detail: {'reason': 'recorded_for', 'member_id': owner, 'customer': customerName(owner)},
        );
      }
      final due = demoStillDue(money, invoice);
      if (due != part.dueCents) {
        demoBankRefuse(
          DkCode.dk409,
          'the amount due changed meanwhile',
          detail: {'invoice_id': invoice.id, 'seen_cents': part.dueCents, 'due_cents': due},
        );
      }
      if (part.amountCents > due) demoBankRefuse(DkCode.dkb02, 'a part is more than what is due on its invoice');
      if (invoice.settledByInvoiceId != null) {
        demoBankRefuse(DkCode.dkb02, 'the invoice is settled by another document');
      }
      if (credits.any((c) => demoPartsOf(money, c.id).any((p) => p.invoiceId == invoice.id))) {
        demoBankRefuse(DkCode.dkb02, 'this receipt already pays this invoice: undo that part first');
      }
    }
  }

  /// The customer whose ledger holds credit [id]; null when the ledger has no such entry.
  String? _customerOf(String id) => money.ledger.where((e) => e.id == id).firstOrNull?.memberId;

  /// What each customer of [parts] pays with, in the order of their first part: what their own [credits] of [line]
  /// still hold, then a further payment of what is missing, made of what the movement has left. One customer on a movement
  /// without a payment takes it whole.
  List<_Share> _sharesOf(StoredBankLine line, List<BankSplitPart> parts, List<DemoReceiptCredit> credits) {
    final byCustomer = <String, List<BankSplitPart>>{};
    for (final part in parts) {
      final customer = money.invoices.firstWhere((i) => i.id == part.invoiceId).memberId;
      (byCustomer[customer] ??= []).add(part);
    }
    final whole = credits.isEmpty && byCustomer.length == 1 && !isSpread(line);
    var left = leftOnLine(line);
    final shares = <_Share>[];
    for (final MapEntry(key: customer, value: mine) in byCustomer.entries) {
      final own = [
        for (final c in credits)
          if (_customerOf(c.id) == customer)
            (id: c.id, isReceipt: c.id == c.receiptId, waiting: c.waiting, cents: demoLeftOf(money, c.id)),
      ];
      int free({required bool waiting}) =>
          own.where((c) => c.waiting == waiting).fold(0, (sum, c) => sum + c.cents);
      final missing = mine.fold(0, (sum, p) => sum + p.amountCents) - free(waiting: false);
      if (missing > 0 && missing <= free(waiting: true)) {
        demoBankRefuse(DkCode.dkb01, 'the credit of this movement awaits the validation of its match');
      }
      if (missing > left) demoBankRefuse(DkCode.dkb02, 'the parts are more than what is left of the receipt');
      final fresh = whole ? line.amountCents : (missing > 0 ? missing : 0);
      left -= fresh;
      shares.add((
        memberId: customer,
        parts: mine,
        // the payments first, then the credits made from them
        free: [
          for (final receipts in [true, false])
            for (final c in own)
              if (c.isReceipt == receipts && !c.waiting && c.cents > 0) (id: c.id, cents: c.cents),
        ],
        fresh: fresh,
      ));
    }
    return shares;
  }

  @override
  Future<BankLineStatus?> unallocateLine(
    String lineId, {
    required String invoiceId,
    required String reason,
    required String requestId,
  }) async {
    demoRequireIssueRight(allowed: mayUnmatch() && knowsLine(lineId));
    final why = reason.trim();
    final content = 'undo $lineId $invoiceId $why';
    if (_answered(requestId, content) case final status?) return status;
    // The undoing of a whole line keeps its request id in its own record.
    if (unmatches.containsKey(requestId)) {
      demoBankRefuse(DkCode.dkg30, 'this request id was already used for a different request');
    }
    if (why.isEmpty) demoBankRefuse(DkCode.dkb02, 'state why the part is undone');
    final line = lineOf(lineId);
    if (!line.isMoneyIn) demoBankRefuse(DkCode.dkb02, 'money out settles no invoice: undo its reconciliation');
    final receiptOf = {for (final c in creditsOf(line)) c.id: c.receiptId};
    final match = money.invoiceMatchesStore[invoiceId];
    // The latest part first: the first payment of an invoice goes last.
    final paid = [
      for (final row in (money.invoiceMatchPaymentsStore[invoiceId] ?? [?match]).reversed)
        if (receiptOf.containsKey(row.paymentLedgerId)) row.paymentLedgerId!,
    ];
    if (paid.isEmpty) demoBankRefuse(DkCode.dkb01, 'this movement does not pay this invoice');
    // A part the customer's own declaration made belongs to that payment.
    final number = money.invoices.where((i) => i.id == invoiceId).firstOrNull?.number;
    if (line.declaredPayment case final declared? when declared.invoiceNumbers.contains(number)) {
      demoBankRefuse(DkCode.dkb04, 'the customer declared this part: detach the movement instead');
    }
    await allOrNone(lineId, () async {
      for (final paymentId in paid) {
        final target = demoUnmatchPart(
          money: money,
          invoiceId: invoiceId,
          paymentId: paymentId,
          closedThrough: booksClosedThrough,
        );
        demoApplyUnmatch(money, target, actingMemberId(), today, reason: why);
      }
      // Of a spread movement the payment that pays nothing any more goes, and its amount is free on the movement.
      takeBackIdle(lineId, {for (final id in paid) receiptOf[id]!}, why, requestId);
    });
    for (final (i, paymentId) in paid.indexed) {
      // Each payment undone has a record of its own.
      unmatches[i == 0 ? requestId : '$requestId/$paymentId'] =
          (lineId: lineId, invoiceId: invoiceId, paymentId: paymentId, reason: why);
    }
    final status = lineAfterUndo(lineId, invoiceId);
    splits[requestId] = (content: content, status: status);
    return status;
  }

  /// The line [lineId] once a part on [invoiceId] is undone: its status, and the one invoice older apps read, which is
  /// the latest its first payment still pays, or none.
  BankLineStatus lineAfterUndo(String lineId, String invoiceId) {
    final line = lineOf(lineId);
    return line.invoiceId == invoiceId ? nameLatest(lineId) : line.status;
  }
}
