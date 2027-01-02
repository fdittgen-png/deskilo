// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' payments a movement of the Demo's bank became, by the server's rules (bank_line_receipts_of,
// bank_line_is_spread, bank_line_left_cents, bank_line_status, bank_line_money_in, bank_line_take_back and
// bank_line_take_back_idle). A movement recorded whole for one customer is one credit of its whole amount. Spread over
// several customers it is one credit per customer, each of exactly their parts, and what they leave over is nobody's:
// it is free on the movement. The Demo keeps no correcting entries: a payment taken back leaves the ledger.

import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import 'bank_unmatch_in.dart' show demoBooksClosedOn;
import 'demo_bank_domain.dart';
import 'demo_money.dart';
import 'money/demo_payment_apply.dart' show demoAllOrNone, demoStillDue;

/// Refuses with the server's [code], its words and the [detail] it sends as JSON.
Never demoBankRefuse(String code, String message, {Map<String, Object?>? detail}) =>
    throw PostgrestException(message: message, code: code, details: detail == null ? null : jsonEncode(detail));

/// One credit that holds money of a movement: a payment, or what a match of one kept as credit. [receiptId] is the
/// payment it comes from; waiting: the match that made it, or one before it, still awaits its approval.
typedef DemoReceiptCredit = ({String id, String receiptId, bool waiting});

/// The payment [receiptId] and every credit a part of it made, step by step, as bank_receipt_credits lists them.
List<DemoReceiptCredit> _receiptCredits(DemoMoney money, String receiptId) {
  final credits = [(id: receiptId, receiptId: receiptId, waiting: false)];
  for (var i = 0; i < credits.length; i++) {
    for (final part in demoPartsOf(money, credits[i].id)) {
      final made = _creditMadeBy(money, credits[i].id, part.invoiceId);
      if (made == null) continue;
      credits.add((id: made.id, receiptId: receiptId, waiting: credits[i].waiting || part.row.pending));
    }
  }
  return credits;
}

/// What ledger credit [paymentId] pays: the invoice, its match and this payment's own row of it.
List<({String invoiceId, InvoiceMatch match, InvoiceMatch row})> demoPartsOf(DemoMoney money, String paymentId) => [
  for (final MapEntry(key: invoiceId, value: match) in money.invoiceMatchesStore.entries)
    // A match without rows of its own is its one payment.
    for (final row in money.invoiceMatchPaymentsStore[invoiceId] ?? [match])
      if (row.paymentLedgerId == paymentId) (invoiceId: invoiceId, match: match, row: row),
];

/// What is free of ledger credit [id]: nothing once moved, or once a later invoice of its month deducted it.
int demoLeftOf(DemoMoney money, String id) {
  final entry = money.ledger.where((e) => e.id == id).firstOrNull;
  if (entry == null || money.movedCredits.containsKey(id)) return 0;
  // A credit a person assigns is no line of a month.
  final deducted = entry.allocationMode == 'legacy' && money.invoices.any(
    (i) =>
        i.memberId == entry.memberId &&
        !i.isVoided &&
        i.period == entry.period &&
        i.issuedAt.isAfter(entry.createdAt),
  );
  return deducted ? 0 : money.remainingOf(entry);
}

/// The credit the match of [invoiceId] by [paymentId] made, if it made one.
LedgerEntry? _creditMadeBy(DemoMoney money, String paymentId, String invoiceId) => money.ledger
    .where((e) => money.creditsMade[e.id] == (paymentId: paymentId, invoiceId: invoiceId))
    .firstOrNull;

/// The payments each movement of the Demo's bank became, and the taking back of one.
mixin DemoBankLineReceipts implements BankStatementRepository {
  DemoMoney get money;
  DateTime get today;
  DateTime? get booksClosedThrough;
  Iterable<StoredBankLine> get allLines;
  String Function(String memberId) get memberName;
  StoredBankLine lineOf(String lineId);
  String newId(String kind);
  BankLineStatus changeLine(String lineId, StoredBankLine Function(StoredBankLine line) change);
  BankLineStatus setLine(
    String lineId,
    BankLineStatus status, {
    ({String? id, String? number})? invoice,
    ({String? memberId})? payment,
    bool? billPayment,
    ({PayoutCandidate? payout, BankSetAside? setAside})? end,
  });

  /// The first payment each movement became, by the movement.
  final paymentsByLine = <String, String>{};

  /// Who took a payment from a movement, by the payment.
  final recorderByPayment = <String, String>{};

  /// The Demo's names of the people of the business, wired by its space.
  String Function(String memberId) recorderName = (_) => '';

  /// The payments of customers beyond the first, by the movement: the next one to take the first place comes first.
  final furtherPayments = <String, List<String>>{};

  /// The payments taken back, by request id.
  final takenBack = <String, ({String lineId, String paymentId, String reason})>{};

  /// Whether the bank has the movement [lineId]; an unknown one is refused as one that may not be touched.
  bool knowsLine(String lineId) => allLines.any((l) => l.id == lineId);

  /// The payment [id], or the credit another customer got when it was moved there: the movement follows it.
  String _whereNow(String id) {
    var now = id;
    while (money.movedCredits.containsKey(now)) {
      now = money.movedCredits[now]!;
    }
    return now;
  }

  /// The customers' payments [line] carries: the one it names, then the further ones.
  List<String> receiptsOf(StoredBankLine line) => [
    if (paymentsByLine[line.id] ?? line.declaredPayment?.id case final first?) _whereNow(first),
    for (final id in furtherPayments[line.id] ?? const <String>[]) _whereNow(id),
  ];

  /// Every credit that holds money of [line], payment by payment.
  List<DemoReceiptCredit> creditsOf(StoredBankLine line) => [
    for (final id in receiptsOf(line)) ..._receiptCredits(money, id),
  ];

  /// The amount of the ledger entry [id]; null when the ledger has none.
  int? _amountOf(String id) => money.ledger.where((e) => e.id == id).firstOrNull?.amountCents;

  /// Whether [line] is spread: its first payment is less than the movement, or an entry stands beside it, so what is
  /// left is nobody's credit.
  bool isSpread(StoredBankLine line) {
    if (line.isMoneyIn && line.booked.entries.isNotEmpty) return true;
    final first = receiptsOf(line).firstOrNull;
    final amount = first == null ? null : _amountOf(first);
    return line.isMoneyIn && amount != null && amount < line.amountCents;
  }

  /// What neither a customer's payment nor an income took of [line], with the fee the bank kept: it is free for
  /// anybody.
  int leftOnLine(StoredBankLine line) {
    if (!line.isMoneyIn) return 0;
    final receipts = receiptsOf(line);
    final whole = line.amountCents - line.booked.takenCents;
    if (receipts.isEmpty) {
      if (line.status != BankLineStatus.open) return 0;
      final int refunded = line.supplierMoney.refunds.fold(0, (sum, r) => sum + r.amountCents);
      return whole - refunded - line.tillMoney.depositedCents;
    }
    if (!isSpread(line)) return 0;
    final int taken = receipts.fold(0, (sum, id) => sum + (_amountOf(id) ?? 0));
    return taken < whole ? whole - taken : 0;
  }

  /// Where a movement with payments stands: pending while a part of any of them waits, matched once the parts of all
  /// add up to the movement, else recorded.
  BankLineStatus standingOf(StoredBankLine line) {
    final parts = [for (final id in receiptsOf(line)) ...demoPartsOf(money, id)];
    if (parts.any((p) => p.row.pending)) return BankLineStatus.pending;
    final paid = parts.fold(0, (sum, p) => sum + p.row.paidCents);
    return paid >= line.amountCents - line.booked.takenCents ? BankLineStatus.matched : BankLineStatus.recorded;
  }

  /// [line] with the status its payments and entries give it now: a decision on a part changes it without a word to the
  /// bank. The reason to wait is told of an open movement alone.
  StoredBankLine withStanding(StoredBankLine line) {
    final booked = line.isMoneyIn && line.booked.entries.isNotEmpty;
    final now = paymentsByLine.containsKey(line.id) || (booked && receiptsOf(line).isNotEmpty)
        ? line.copyWith(status: standingOf(line))
        : booked && line.status == BankLineStatus.open && leftOnLine(line) <= 0
        ? line.copyWith(status: BankLineStatus.matched)
        : line;
    return now.status == BankLineStatus.open || now.booked.toClarify == null
        ? now
        : now.copyWith(booked: now.booked.waitingFor(null));
  }

  /// [line] with where its money went: the parts of its payments and of the credits those made, what of them all is
  /// still credit, and what is free on the movement.
  StoredBankLine withAllocations(StoredBankLine line) {
    if (!line.isMoneyIn) return line;
    final parts = <({BankAllocation part, DateTime at, int n})>[];
    var left = 0;
    for (final credit in creditsOf(line)) {
      for (final (:invoiceId, :match, :row) in demoPartsOf(money, credit.id)) {
        final invoice = money.invoices.where((x) => x.id == invoiceId).firstOrNull;
        if (invoice == null) continue;
        final made = _creditMadeBy(money, credit.id, invoiceId)?.amountCents ?? 0;
        final part = _part(invoice, match, row, row.paidCents - made, credit.receiptId);
        parts.add((part: part, at: row.matchedAt, n: parts.length));
      }
      left += demoLeftOf(money, credit.id);
    }
    // in the order they were paid; those of one moment as the payments stand
    parts.sort((a, b) => a.at == b.at ? a.n - b.n : a.at.compareTo(b.at));
    return line.copyWith(
      booked: line.booked.recordedAs(_recordedBy(line)),
      allocated: (parts: [for (final p in parts) p.part], creditLeft: left, leftOnLine: leftOnLine(line)),
    );
  }

  /// Who of the business recorded the payments of [line], as bank_line_recorded_by_name: whoever entered one for the
  /// customer, or took it from the movement; nobody for one the customer declared.
  String _recordedBy(StoredBankLine line) {
    final names = <String>{};
    for (final id in receiptsOf(line)) {
      // entered by hand, or credited by the decision on its request
      final asked = money.eventRepository?.events
          .where((e) => id == 'ledger-${e.id}' || RegExp('^decided-${RegExp.escape(e.id)}-[0-9]+\$').hasMatch(id))
          .firstOrNull;
      final by = asked == null
          ? recorderByPayment[id]
          : asked.actorMemberId == asked.subjectMemberId
          ? null
          : asked.actorMemberId;
      if (by != null && recorderName(by).isNotEmpty) names.add(recorderName(by));
    }
    return (names.toList()..sort()).join(', ');
  }

  /// The part [row] of [invoice] as the server says it; [cents] is without the credit it made.
  BankAllocation _part(Invoice invoice, InvoiceMatch match, InvoiceMatch row, int cents, String receiptId) {
    final due = demoStillDue(money, invoice);
    final closed = invoice.isVoided || invoice.settledByInvoiceId != null || match.writeoffAt != null;
    return BankAllocation(
      invoiceId: invoice.id,
      number: invoice.number,
      memberId: invoice.memberId,
      customer: invoice.memberName,
      receiptId: receiptId,
      amountCents: cents,
      stillDueCents: closed || due < 0 ? 0 : due,
      pending: row.pending,
      day: DateTime.utc(row.matchedAt.year, row.matchedAt.month, row.matchedAt.day),
    );
  }

  /// The name of the customer [memberId]: the Demo's own, else the one on their invoices.
  String customerName(String memberId) {
    final known = memberName(memberId);
    if (known.isNotEmpty) return known;
    return money.invoices.where((i) => i.memberId == memberId).lastOrNull?.memberName ?? '';
  }

  /// Books [cents] of [line] as a payment of [memberId]; its id. [explicit]: only an assignment spends it, never the
  /// invoice of a month.
  String _book(StoredBankLine line, String memberId, int cents, {required bool explicit}) {
    final id = newId('payment');
    final entry = LedgerEntry(
      id: id,
      memberId: memberId,
      kind: LedgerKind.credit,
      category: LedgerCategory.payment,
      amountCents: cents,
      description: line.reference.isNotEmpty ? line.reference : line.remittance,
      period: yearMonth(line.valueDate.year, line.valueDate.month),
      createdAt: today,
      occurredOn: line.valueDate,
    );
    money.ledger.add(explicit ? entry.copyWith(allocationMode: 'explicit') : entry);
    if (money.eventRepository?.respondingMemberId case final by?) recorderByPayment[id] = by;
    return id;
  }

  /// The payment [line] is, booked whole for [memberId] when it is none yet; its id.
  String bookReceipt(StoredBankLine line, String memberId) =>
      _whereNow(paymentsByLine[line.id] ??= _book(line, memberId, line.amountCents, explicit: false));

  /// Books the [shares] of the customers of one request, in their order, as payments of [line]; their ids. The first is
  /// the movement's first payment when it had none.
  List<String> bookShares(StoredBankLine line, List<({String memberId, int cents})> shares) {
    final booked = [for (final s in shares) (id: _book(line, s.memberId, s.cents, explicit: true), cents: s.cents)];
    var further = booked;
    if (!paymentsByLine.containsKey(line.id) && line.declaredPayment == null && booked.isNotEmpty) {
      paymentsByLine[line.id] = booked.first.id;
      further = booked.sublist(1);
    }
    // of one request the largest takes the first place first
    (furtherPayments[line.id] ??= []).addAll([
      for (final b in [...further]..sort((a, b) => b.cents.compareTo(a.cents))) b.id,
    ]);
    return [for (final b in booked) b.id];
  }

  /// Runs [write] on the movement [lineId]; when it is refused, the money store, the movement and its payments are as
  /// they were.
  Future<void> allOrNone(String lineId, Future<void> Function() write) async {
    final before = lineOf(lineId);
    final first = paymentsByLine[lineId];
    final further = [...?furtherPayments[lineId]];
    try {
      await demoAllOrNone(money, write);
    } on Object {
      first == null ? paymentsByLine.remove(lineId) : paymentsByLine[lineId] = first;
      furtherPayments[lineId] = further;
      changeLine(lineId, (_) => before);
      rethrow;
    }
  }

  /// Refuses the taking back of payment [paymentId] that pays something, was spent, or stands in a closed period.
  void _requireIdle(String paymentId) {
    final entry = money.ledger.firstWhere((e) => e.id == paymentId);
    if (demoPartsOf(money, paymentId).isNotEmpty || (money.usedPaymentCents[paymentId] ?? 0) > 0) {
      demoBankRefuse(DkCode.dkb04, 'this payment is assigned to an invoice: undo that assignment first');
    }
    if (demoLeftOf(money, paymentId) != entry.amountCents) {
      demoBankRefuse(DkCode.dkb04, 'an invoice of its month already deducted this payment: correct that invoice first');
    }
    _requireOpenBooks(paymentId);
  }

  /// Refuses the taking back of payment [paymentId] whose day stands in a closed period.
  void _requireOpenBooks(String paymentId) {
    final entry = money.ledger.firstWhere((e) => e.id == paymentId);
    if (demoBooksClosedOn(entry.occurredOn ?? entry.createdAt, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb06, 'this payment is dated inside a closed period of the books');
    }
  }

  /// Takes the payment [paymentId] of the movement [lineId] back for [reason]: its amount is free on the movement. When
  /// it was the first, the next one takes its place; without another the movement is open.
  Future<BankLineStatus> takeBack(String lineId, String paymentId, String reason, String requestId) async {
    _requireOpenBooks(paymentId);
    await allOrNone(lineId, () async {
      // the deposit invoice made from this payment goes with it; an invoice somebody assigned it to still refuses
      await money.onPaymentBack?.call(paymentId);
      _requireIdle(paymentId);
      _forget(lineId, paymentId, reason, requestId);
    });
    return lineOf(lineId).status;
  }

  /// The taking back itself, once nothing refuses it.
  void _forget(String lineId, String paymentId, String reason, String requestId) {
    money.ledger.removeWhere((e) => e.id == paymentId);
    takenBack[requestId] = (lineId: lineId, paymentId: paymentId, reason: reason);
    final further = furtherPayments[lineId] ?? [];
    if (further.where((id) => _whereNow(id) == paymentId).firstOrNull case final gone?) {
      further.remove(gone);
      return;
    }
    if (further.isEmpty) {
      paymentsByLine.remove(lineId);
      setLine(lineId, BankLineStatus.open, invoice: (id: null, number: null), payment: (memberId: null));
      return;
    }
    paymentsByLine[lineId] = further.removeAt(0);
    nameLatest(lineId);
  }

  /// Has the movement [lineId] name the latest invoice its first payment pays, or none, for an app that reads one.
  BankLineStatus nameLatest(String lineId) {
    final line = lineOf(lineId);
    final next = demoPartsOf(money, receiptsOf(line).first).lastOrNull?.invoiceId;
    final number = money.invoices.where((i) => i.id == next).firstOrNull?.number;
    return setLine(lineId, line.status, invoice: (id: next, number: number), payment: (memberId: null));
  }

  /// Takes back those of [payments], whose parts were just undone or refused, that pay nothing any more, so their
  /// amount is free on the spread movement [lineId]. Another payment that pays nothing stays: it is a credit for a
  /// reason of its own, and so does the payment a customer declared: it is theirs whatever it pays. Does nothing on a
  /// movement recorded whole for one customer.
  void takeBackIdle(String lineId, Iterable<String> payments, String reason, String requestId) {
    final line = lineOf(lineId);
    if (!isSpread(line)) return;
    final receipts = receiptsOf(line);
    final declared = line.declaredPayment == null ? null : _whereNow(line.declaredPayment!.id);
    final idle = [
      // the first payment last, so that the ones that go never take its place
      for (final id in [...receipts.skip(1), receipts.first])
        if (payments.contains(id) && id != declared && demoPartsOf(money, id).isEmpty) id,
    ]..forEach(_requireIdle);
    for (final id in idle) {
      _forget(lineId, id, reason, '$requestId/$id/back');
    }
  }

  /// A part of payment [paymentId] was not approved by request [requestId]: on a spread movement its amount is free
  /// again. In a closed period of the books the payment stays that customer's credit.
  void partNotApproved(String paymentId, String requestId) {
    final line = allLines.where((l) => l.isMoneyIn && receiptsOf(l).contains(paymentId)).firstOrNull;
    if (line == null || demoBooksClosedOn(line.valueDate, booksClosedThrough)) return;
    takeBackIdle(line.id, [paymentId], 'not approved', requestId);
  }
}
