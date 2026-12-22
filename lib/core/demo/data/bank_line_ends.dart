// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 checkpoint 4a -- the Demo's two more ends of a bank line, by the
// server's rules (take_bank_line_payment_v1, pay_bill_from_bank_line_v1,
// reverse_bank_line_bill_payment_v1 and the undo of a payment that names no
// invoice in unmatch_bank_line_in_v1): money in becomes a customer's payment
// with no invoice yet, money out pays an open supplier's bill of the Demo's
// own purchases, each undone with a reason. #5136 checkpoint 4b -- the last
// two (link_bank_line_payout_v1, set_aside_bank_line_v1, reopen_bank_line_v1):
// money in is the arrival of a provider's payout of its amount and currency,
// any line is set aside with a kind, and either is reopened with a reason;
// nothing is booked. Every refusal is the server's.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/bank/bank_records.dart';
import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import 'bank_unmatch_in.dart' show DemoLinePart, DemoReportedPayment, demoRequireIssueRight;
import 'demo_money.dart';
import 'money/demo_payment_apply.dart' show demoStillDue;
import 'purchase_repository.dart';
import 'purchases/demo_purchases_domain.dart';

PostgrestException _demoBankRefusal(String code, String message) => PostgrestException(message: message, code: code);

/// The bills of a Demo space a movement out may pay, and their payment.
abstract interface class DemoBankBills {
  /// The open supplier's bills in [currency] with something left to pay.
  List<BillCandidate> openBills(String currency);

  /// Pays [cents] of [bill] on [paidOn]; answers the payment's allocation.
  Future<String> pay(
    BillCandidate bill, {
    required int cents,
    required DateTime paidOn,
    required String requestId,
    required String reference,
  });

  /// Reverses the payment [allocationId] for [reason].
  Future<void> reverse(String allocationId, {required String reason, required String requestId});
}

/// #5201 -- the bill recorded from a debit, and the purchase of a payable: over a Demo space's own purchases.
abstract interface class DemoBankBillSources {
  /// The live bill recorded from [lineId].
  BankLineBill? billOfLine(String lineId);

  /// The purchase whose payable [obligationId] is.
  String? purchaseOf(String obligationId);

  /// The line the purchase [purchaseId] was recorded from.
  String? sourceLineOf(String purchaseId);
}

/// [DemoBankBills] over a Demo space's own purchases.
class DemoPurchaseBankBills implements DemoBankBills, DemoBankBillSources {
  const DemoPurchaseBankBills(this._purchases, this._workspaceId);

  final FakePurchaseRepository _purchases;
  final String _workspaceId;

  @override
  List<BillCandidate> openBills(String currency) => [
    for (final row in _purchases.payables)
      if (row.obligation case final o
          when o.creditorKind == CreditorKind.supplier &&
              o.state == ObligationState.open &&
              o.currency == currency &&
              o.remainingCents > 0)
        BillCandidate(
          obligationId: o.id,
          revision: o.revision,
          supplier: o.creditorName ?? '',
          reference: row.purchase.reference,
          dueOn: o.dueOn,
          amountCents: o.amountCents,
          remainingCents: o.remainingCents,
        ),
  ];

  @override
  Future<String> pay(
    BillCandidate bill, {
    required int cents,
    required DateTime paidOn,
    required String requestId,
    required String reference,
  }) async {
    final o = await _purchases.recordReimbursement(
      _workspaceId,
      ReimbursementCommand(
        obligationId: bill.obligationId,
        amountCents: cents,
        revision: bill.revision,
        requestId: requestId,
        paidOn: paidOn,
        reference: reference,
        creditorKind: CreditorKind.supplier,
      ),
    );
    return o.allocations.lastWhere((a) => a.reversible).id;
  }

  @override
  BankLineBill? billOfLine(String lineId) {
    for (final MapEntry(key: purchase, value: line) in _purchases.sourceLines.entries) {
      if (line != lineId) continue;
      final doc = _purchases.documents.where((d) => d.summary.id == purchase).firstOrNull;
      final state = BankLineBillState.fromWire(doc?.summary.state.name);
      if (doc == null || state == null) continue;
      return BankLineBill(
        purchaseId: purchase,
        state: state,
        reference: doc.summary.reference,
        obligationId: _purchases.payables
            .where((r) => r.obligation.purchaseId == purchase && r.obligation.creditorKind == CreditorKind.supplier)
            .firstOrNull
            ?.obligation
            .id,
      );
    }
    return null;
  }

  @override
  String? purchaseOf(String obligationId) =>
      _purchases.payables.where((r) => r.obligation.id == obligationId).firstOrNull?.obligation.purchaseId;

  @override
  String? sourceLineOf(String purchaseId) => _purchases.sourceLines[purchaseId];

  @override
  Future<void> reverse(String allocationId, {required String reason, required String requestId}) async {
    final row = _purchases.payables.firstWhere(
      (r) => r.obligation.allocations.any((a) => a.id == allocationId),
      orElse: () => throw _demoBankRefusal(DkCode.dkb02, 'this payment pays no bill'),
    );
    await _purchases.reverseAllocation(
      _workspaceId,
      allocationId: allocationId,
      revision: row.obligation.revision,
      reason: reason,
      requestId: requestId,
    );
  }
}

/// L3: the credit [line] becomes on [memberId], as match_bank_line_v1 books it; answers its id.
String _demoTakeAsPayment(DemoMoney money, StoredBankLine line, String memberId, String id, DateTime today) {
  if (line.status == BankLineStatus.review || line.status == BankLineStatus.duplicate || !line.isMoneyIn) {
    throw _demoBankRefusal(DkCode.dkb02, 'this movement is no customer\'s payment');
  }
  if (line.status != BankLineStatus.open) throw _demoBankRefusal(DkCode.dkb01, 'this movement is already a payment');
  money.ledger.add(
    LedgerEntry(
      id: id,
      memberId: memberId,
      kind: LedgerKind.credit,
      category: LedgerCategory.payment,
      amountCents: line.amountCents,
      description: line.reference.isNotEmpty ? line.reference : line.remittance,
      period: yearMonth(line.valueDate.year, line.valueDate.month),
      createdAt: today,
      occurredOn: line.valueDate,
    ),
  );
  return id;
}

/// L3 undo: the payment [paymentId] is taken back. The Demo keeps no correcting entries, so the credit goes; one
/// an invoice took since is refused (DKB04), as the server refuses it.
void _demoTakeBack(DemoMoney money, String paymentId) {
  if ((money.usedPaymentCents[paymentId] ?? 0) > 0) {
    throw _demoBankRefusal(DkCode.dkb04, 'this payment is assigned to an invoice: undo that assignment first');
  }
  money.ledger.removeWhere((e) => e.id == paymentId);
}

/// The refusal of a request id used for another line.
Never _demoRequestReused() =>
    throw _demoBankRefusal(PgCode.invalidParameterValue, 'this request id was already used for a different request');

/// The three commands of checkpoint 4a over the Demo's bank repository, and the undo of L3 and of L5's link alone.
mixin DemoBankLineEnds implements BankStatementRepository {
  DemoMoney get money;
  DateTime get today;
  Map<String, String> get paymentsByLine;
  Map<String, ({String lineId, String paymentId, String reason})> get unreconciliations;
  bool Function() get mayUnmatch;
  String newId(String kind);
  StoredBankLine lineOf(String lineId);
  BankLineStatus mapPart(String lineId, BankLinePayment payment, {DemoReportedPayment? reported});
  DemoLinePart takePart(String lineId, String? paymentId);
  BankLineStatus dropPart(String lineId, DemoLinePart part);
  Map<String, List<DemoLinePart>> get lineParts;
  Iterable<StoredBankLine> get allLines;
  String statementOf(String lineId);
  BankLineStatus setLine(
    String lineId,
    BankLineStatus status, {
    ({String? id, String? number})? invoice,
    ({String? memberId})? payment,
    bool? billPayment,
  });

  /// The Demo's names of its members, wired by its space.
  String Function(String memberId) memberName = (_) => '';

  /// The space's own purchases, when it keeps any.
  DemoBankBills? bills;

  /// L3 undone, by request id.
  final takenBack = <String, ({String lineId, String paymentId, String reason})>{};
  final _taken = <String, ({String lineId, String memberId})>{};
  final _billPaid = <String, ({String lineId, String allocationId, BillCandidate bill, int cents})>{};

  /// #5201 -- the bills each payment of a bill paid, by its allocation.
  Map<String, BillCandidate> get billsPaid => {for (final p in _billPaid.values) p.allocationId: p.bill};

  /// The payments of bills unlinked from their line and still reported as made: a movement out may reconcile them.
  final unlinkedBillPayments = <DemoReportedPayment>[];

  @override
  Future<BankLineStatus?> takeAsPayment(String lineId, {required String memberId, required String requestId}) async {
    demoRequireIssueRight(allowed: mayUnmatch());
    if (_taken[requestId] case final done?) {
      if (done.lineId != lineId || done.memberId != memberId) _demoRequestReused();
      return lineOf(lineId).status;
    }
    paymentsByLine[lineId] = _demoTakeAsPayment(money, lineOf(lineId), memberId, newId('payment'), today);
    _taken[requestId] = (lineId: lineId, memberId: memberId);
    return setLine(lineId, BankLineStatus.recorded, payment: (memberId: memberId));
  }

  /// L3 undo of [lineId] for [reason]: the payment is taken back and the line is open again.
  BankLineStatus takeBack(String lineId, String reason, String requestId) {
    if (takenBack[requestId] case final done?) {
      if (done.lineId != lineId) _demoRequestReused();
      return lineOf(lineId).status;
    }
    final payment = paymentsByLine[lineId]!;
    _demoTakeBack(money, payment);
    paymentsByLine.remove(lineId);
    takenBack[requestId] = (lineId: lineId, paymentId: payment, reason: reason);
    return setLine(lineId, BankLineStatus.open, payment: (memberId: null));
  }

  @override
  Future<BankLineStatus?> payBill(String lineId, {required BillCandidate bill, required String requestId}) async {
    if (_billPaid[requestId] case final done?) {
      if (done.lineId != lineId) _demoRequestReused();
      return lineOf(lineId).status;
    }
    final line = lineOf(lineId);
    if (line.isMoneyIn || line.status != BankLineStatus.open || line.leftCents <= 0) {
      throw _demoBankRefusal(DkCode.dkb01, 'this movement is not open money out');
    }
    // #5202 -- the least of what is left of the line and what remains of the bill.
    final cents = line.leftCents < bill.remainingCents ? line.leftCents : bill.remainingCents;
    final allocation = await (bills ?? (throw _demoBankRefusal(DkCode.dkb02, 'unknown bill'))).pay(
      bill,
      cents: cents,
      paidOn: line.valueDate,
      requestId: requestId,
      reference: line.reference.isNotEmpty ? line.reference : line.remittance,
    );
    _billPaid[requestId] = (lineId: lineId, allocationId: allocation, bill: bill, cents: cents);
    return mapPart(
      lineId,
      BankLinePayment(
        id: allocation,
        amountCents: cents,
        payee: bill.supplier,
        reference: bill.reference,
        billPayment: true,
      ),
    );
  }

  @override
  Future<BankLineStatus?> reverseBillPayment(
    String lineId, {
    required String reason,
    required String requestId,
    String? paymentId,
  }) async {
    if (unreconciliations[requestId] case final done?) {
      if (done.lineId != lineId) _demoRequestReused();
      return lineOf(lineId).status;
    }
    if (reason.trim().isEmpty) throw _demoBankRefusal(PgCode.invalidParameterValue, 'state why the payment is undone');
    // A line that pays no bill is refused as before #5202; else the payment named, or the line's only one.
    if (!_billPaid.values.any((p) => p.lineId == lineId)) {
      throw _demoBankRefusal(DkCode.dkb02, 'this payment pays no bill: undo the reconciliation alone');
    }
    final part = takePart(lineId, paymentId);
    final paid = _billPaid.values.where((p) => p.allocationId == part.payment.id).firstOrNull;
    if (paid == null) throw _demoBankRefusal(DkCode.dkb02, 'this payment pays no bill: undo the reconciliation alone');
    await bills!.reverse(paid.allocationId, reason: reason.trim(), requestId: requestId);
    _billPaid.removeWhere((_, p) => p.allocationId == paid.allocationId);
    unreconciliations[requestId] = (lineId: lineId, paymentId: paid.allocationId, reason: reason.trim());
    return dropPart(lineId, part);
  }

  /// #5201 -- the line [purchaseId] was recorded from and the lines whose bill payments paid it.
  @override
  Future<PurchaseBankLines> fetchPurchaseLines(String workspaceId, String purchaseId) async {
    final sources = bills is DemoBankBillSources ? bills! as DemoBankBillSources : null;
    if (sources == null) return const PurchaseBankLines();
    PurchaseBankLine read(StoredBankLine l, int? paid) => PurchaseBankLine(
      id: l.id,
      statementId: statementOf(l.id),
      bookingDate: l.bookingDate,
      amountCents: l.amountCents,
      currency: l.currency,
      counterpartyName: l.counterpartyName,
      reference: l.reference,
      paidCents: paid,
    );
    final from = sources.sourceLineOf(purchaseId);
    final paid = <String, int>{};
    for (final p in _billPaid.values) {
      if (sources.purchaseOf(p.bill.obligationId) != purchaseId) continue;
      if (!(lineParts[p.lineId] ?? const <DemoLinePart>[]).any((x) => x.payment.id == p.allocationId)) continue;
      paid[p.lineId] = (paid[p.lineId] ?? 0) + p.cents;
    }
    return PurchaseBankLines(
      from: from == null ? null : read(lineOf(from), null),
      paidBy: [
        for (final l in allLines)
          if (paid[l.id] case final cents?) read(l, cents),
      ],
    );
  }

  /// The undo of L5's link alone for the bill's payment [part] of [lineId]: the bill stays paid by a payment
  /// reported as made, which a movement out may reconcile again.
  void unlinkBill(String lineId, DemoLinePart part, String requestId, String reason) {
    final paid = _billPaid.values.firstWhere((p) => p.allocationId == part.payment.id);
    _billPaid.removeWhere((_, p) => p.allocationId == paid.allocationId);
    final line = lineOf(lineId);
    unlinkedBillPayments.add((
      payment: OutgoingCandidate(
        id: paid.allocationId,
        amountCents: paid.cents,
        paidOn: line.valueDate,
        reference: paid.bill.reference,
        payee: paid.bill.supplier,
      ),
      currency: line.currency,
    ));
    unreconciliations[requestId] = (lineId: lineId, paymentId: paid.allocationId, reason: reason);
  }
}

/// One closing of a line, by request id: the line, and the payout or kind.
typedef DemoBankClosure = ({String lineId, String? payoutId, BankSetAsideKind? kind});

/// The three commands of checkpoint 4b over the Demo's bank repository.
mixin DemoBankLineCloses implements BankStatementRepository {
  StoredBankLine lineOf(String lineId);
  bool Function() get mayUnmatch;
  BankLineStatus setLine(
    String lineId,
    BankLineStatus status, {
    ({String? id, String? number})? invoice,
    ({String? memberId})? payment,
    bool? billPayment,
    ({PayoutCandidate? payout, BankSetAside? setAside})? end,
  });

  /// The payouts the space's provider reported, with their currency.
  final payouts = <({PayoutCandidate payout, String currency})>[];

  /// The lines closed and reopened, by request id.
  final closures = <String, DemoBankClosure>{};
  final reopenings = <String, ({String lineId, String reason})>{};

  /// The payouts of [line]'s amount and currency that arrived by no line yet.
  List<PayoutCandidate> payoutCandidatesOf(StoredBankLine line, Iterable<StoredBankLine> all) {
    final taken = {for (final l in all) ?l.payout?.id};
    return [
      for (final p in payouts)
        if (p.currency == line.currency && p.payout.amountCents == line.amountCents && !taken.contains(p.payout.id))
          p.payout,
    ];
  }

  /// Every line of every statement, to tell a payout already arrived.
  Iterable<StoredBankLine> get allLines;

  void _requireRight(StoredBankLine line) {
    if (line.isMoneyIn) demoRequireIssueRight(allowed: mayUnmatch());
  }

  void _requireOpen(StoredBankLine line) {
    if (line.status == BankLineStatus.review || line.status == BankLineStatus.duplicate) {
      throw _demoBankRefusal(DkCode.dkb02, 'review this movement first');
    }
    if (line.status != BankLineStatus.open) throw _demoBankRefusal(DkCode.dkb01, 'this movement is not open');
  }

  /// The answer to a request already answered; null for a new one.
  BankLineStatus? _replayed(String requestId, String lineId, DemoBankClosure asked) {
    final done = closures[requestId];
    if (done == null) return null;
    if (done != asked) throw _demoBankRefusal(DkCode.dkg30, 'this request id was already used for a different request');
    return lineOf(lineId).status;
  }

  @override
  Future<BankLineStatus?> linkPayout(String lineId, {required String payoutId, required String requestId}) async {
    final line = lineOf(lineId);
    _requireRight(line);
    if (_replayed(requestId, lineId, (lineId: lineId, payoutId: payoutId, kind: null)) case final s?) return s;
    if (!line.isMoneyIn) throw _demoBankRefusal(DkCode.dkb02, 'money out is no payout\'s arrival');
    _requireOpen(line);
    final payout = payouts.where((p) => p.payout.id == payoutId).firstOrNull;
    if (payout == null || payout.currency != line.currency || payout.payout.amountCents != line.amountCents) {
      throw _demoBankRefusal(DkCode.dkb02, 'the payout and the movement differ');
    }
    if (allLines.any((l) => l.payout?.id == payoutId)) {
      throw _demoBankRefusal(DkCode.dkb01, 'this payout already arrived by another movement');
    }
    closures[requestId] = (lineId: lineId, payoutId: payoutId, kind: null);
    return setLine(lineId, BankLineStatus.payout, end: (payout: payout.payout, setAside: null));
  }

  @override
  Future<BankLineStatus?> setAside(
    String lineId, {
    required BankSetAsideKind kind,
    required String note,
    required String requestId,
  }) async {
    final line = lineOf(lineId);
    _requireRight(line);
    if (_replayed(requestId, lineId, (lineId: lineId, payoutId: null, kind: kind)) case final s?) return s;
    final said = note.trim();
    if (said.length > bankSetAsideNoteWidth || (kind == BankSetAsideKind.other && said.isEmpty)) {
      throw _demoBankRefusal(DkCode.dkb02, 'say what this movement is');
    }
    _requireOpen(line);
    closures[requestId] = (lineId: lineId, payoutId: null, kind: kind);
    final aside = BankSetAside(kind: kind, note: said);
    return setLine(lineId, BankLineStatus.setAside, end: (payout: null, setAside: aside));
  }

  @override
  Future<BankLineStatus?> reopen(String lineId, {required String reason, required String requestId}) async {
    final line = lineOf(lineId);
    _requireRight(line);
    if (reopenings[requestId] case final done?) {
      if (done.lineId != lineId) _demoRequestReused();
      return line.status;
    }
    if (reason.trim().isEmpty) throw _demoBankRefusal(DkCode.dkb02, 'state why the movement is reopened');
    if (!line.status.isClosed) {
      throw _demoBankRefusal(DkCode.dkb01, 'this movement is neither set aside nor a payout\'s arrival');
    }
    reopenings[requestId] = (lineId: lineId, reason: reason.trim());
    return setLine(lineId, BankLineStatus.open, end: (payout: null, setAside: null));
  }
}

/// [line] with where its money went, by the server's rules (bank_line_money_in and payment_left_cents of 1281): the
/// parts of its payment, then the parts paid from each credit a part made, and what of them all is still free. Read
/// now from [money]; [paymentId] is the payment the line became, null for none.
StoredBankLine demoWithAllocations(DemoMoney money, StoredBankLine line, String? paymentId) {
  if (!line.isMoneyIn) return line;
  final parts = <BankAllocation>[];
  var left = 0;
  // The line follows a payment moved to another customer, as the server points it at the new credit.
  var received = paymentId;
  while (money.movedCredits.containsKey(received)) {
    received = money.movedCredits[received];
  }
  final ledgers = [?received];
  for (var i = 0; i < ledgers.length; i++) {
    final id = ledgers[i];
    for (final MapEntry(key: invoiceId, value: match) in money.invoiceMatchesStore.entries) {
      // A match without rows of its own is its one payment.
      final rows = money.invoiceMatchPaymentsStore[invoiceId] ?? [match];
      for (final row in rows.where((r) => r.paymentLedgerId == id)) {
        final invoice = money.invoices.where((x) => x.id == invoiceId).firstOrNull;
        if (invoice == null) continue;
        final made = _creditMadeBy(money, id, invoiceId);
        if (made != null) ledgers.add(made.id);
        parts.add(_part(money, invoice, match, row, row.paidCents - (made?.amountCents ?? 0)));
      }
    }
    left += _left(money, id);
  }
  return line.copyWith(allocated: (parts: parts, creditLeft: left));
}

/// The credit the match of [invoiceId] by [paymentId] made, if it made one.
LedgerEntry? _creditMadeBy(DemoMoney money, String paymentId, String invoiceId) => money.ledger
    .where((e) => money.creditsMade[e.id] == (paymentId: paymentId, invoiceId: invoiceId))
    .firstOrNull;

/// The part [row] of [invoice] as the server says it; [cents] is without the credit it made.
BankAllocation _part(DemoMoney money, Invoice invoice, InvoiceMatch match, InvoiceMatch row, int cents) {
  final due = demoStillDue(money, invoice);
  final closed = invoice.isVoided || invoice.settledByInvoiceId != null || match.writeoffAt != null;
  return BankAllocation(
    invoiceId: invoice.id,
    number: invoice.number,
    amountCents: cents,
    stillDueCents: closed || due < 0 ? 0 : due,
    pending: match.pending,
    day: DateTime.utc(row.matchedAt.year, row.matchedAt.month, row.matchedAt.day),
  );
}

/// What is free of ledger credit [id]: nothing once moved, or once a later invoice of its month deducted it.
int _left(DemoMoney money, String id) {
  final entry = money.ledger.where((e) => e.id == id).firstOrNull;
  if (entry == null || money.movedCredits.containsKey(id)) return 0;
  final deducted = money.invoices.any(
    (i) =>
        i.memberId == entry.memberId &&
        !i.isVoided &&
        i.period == entry.period &&
        i.issuedAt.isAfter(entry.createdAt),
  );
  return deducted ? 0 : money.remainingOf(entry);
}
