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
import 'bank_unmatch_in.dart' show demoRequireIssueRight;
import 'demo_money.dart';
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

/// [DemoBankBills] over a Demo space's own purchases.
class DemoPurchaseBankBills implements DemoBankBills {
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

  /// The payments of bills unlinked from their line and still reported as made: a movement out may reconcile them.
  final unlinkedBillPayments = <({OutgoingCandidate payment, String currency})>[];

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
    if (line.isMoneyIn || line.status != BankLineStatus.open) {
      throw _demoBankRefusal(DkCode.dkb01, 'this movement is not open money out');
    }
    final allocation = await (bills ?? (throw _demoBankRefusal(DkCode.dkb02, 'unknown bill'))).pay(
      bill,
      cents: -line.amountCents,
      paidOn: line.valueDate,
      requestId: requestId,
      reference: line.reference.isNotEmpty ? line.reference : line.remittance,
    );
    _billPaid[requestId] = (lineId: lineId, allocationId: allocation, bill: bill, cents: -line.amountCents);
    return setLine(lineId, BankLineStatus.reconciled, billPayment: true);
  }

  @override
  Future<BankLineStatus?> reverseBillPayment(String lineId, {required String reason, required String requestId}) async {
    if (unreconciliations[requestId] case final done?) {
      if (done.lineId != lineId) _demoRequestReused();
      return lineOf(lineId).status;
    }
    if (reason.trim().isEmpty) throw _demoBankRefusal(PgCode.invalidParameterValue, 'state why the payment is undone');
    final paid = _billPaid.values.where((p) => p.lineId == lineId).lastOrNull;
    if (paid == null || lineOf(lineId).status != BankLineStatus.reconciled) {
      throw _demoBankRefusal(DkCode.dkb02, 'this payment pays no bill: undo the reconciliation alone');
    }
    await bills!.reverse(paid.allocationId, reason: reason.trim(), requestId: requestId);
    _billPaid.removeWhere((_, p) => p.lineId == lineId);
    unreconciliations[requestId] = (lineId: lineId, paymentId: paid.allocationId, reason: reason.trim());
    return setLine(lineId, BankLineStatus.open, billPayment: false);
  }

  /// The undo of L5's link alone: the bill stays paid by a payment reported as made. False when [lineId] paid no bill.
  bool unlinkBill(String lineId, String requestId, String reason) {
    final paid = _billPaid.values.where((p) => p.lineId == lineId).lastOrNull;
    if (paid == null) return false;
    _billPaid.removeWhere((_, p) => p.lineId == lineId);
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
    return true;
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
