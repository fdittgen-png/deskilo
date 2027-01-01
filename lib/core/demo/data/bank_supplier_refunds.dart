// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's twin of what the server does with a supplier's money on a bank
// movement: the refunds money in brings, the credits it could pay back, and the
// bills money out would pay if they did not wait; with the server's refusals.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import 'bank_line_ends.dart';
import 'bank_line_split.dart';
import 'bank_statement_demo_seed.dart';
import 'bank_unmatch_in.dart';
import 'demo_bank_domain.dart';
import 'purchases/demo_purchases_domain.dart' show SupplierCredit;

/// What the Demo's bank page reads of the space's purchases and writes back to them.
abstract interface class DemoBankSupplierMoney {
  /// What the suppliers owe, with what is left of it.
  List<SupplierCredit> credits();

  /// The bills in [currency] that wait: held, for their approval, or drafts.
  List<WaitingBill> waitingBills(String currency);

  /// The open bills in [currency] that credit notes lowered, each with what they took off.
  List<BillCandidate> creditedBills(String currency);

  /// Makes the supplier of [bill] owe [cents] of its notes, so that the bill takes as much more, and pays it as it stands
  /// then with [pay]; a refused payment leaves the notes where they were.
  Future<T> givingBack<T>(BillCandidate bill, int cents, Future<T> Function(BillCandidate) pay);

  /// Records that the movement [lineId] paid back [cents] of [creditId].
  void refund(String lineId, String creditId, int cents);

  /// Takes back every refund the movement [lineId] brought.
  void takeBack(String lineId);
}

PostgrestException _refusal(String code, String message, [String? details]) =>
    PostgrestException(message: message, code: code, details: details);

/// The refunds of suppliers on the Demo's bank movements.
mixin DemoBankSupplierRefunds
    on DemoBankLineEnds, DemoBankLineCloses, DemoBankLineLinks, DemoBankLinePairs, DemoBankLineSplit {
  /// Whether the person records outgoing payments, wired by the space.
  bool Function() mayPaySuppliers = () => true;

  /// Whether the person may open the bills of suppliers, wired by the space.
  bool Function() mayOpenBills = () => true;

  final _refundRequests = <String, String>{};

  DemoBankSupplierMoney? get _money => switch (bills) {
    final DemoBankSupplierMoney m => m,
    _ => null,
  };

  /// [line] with the credits it could pay back or the bills that wait for its money.
  StoredBankLine withSupplierMoney(StoredBankLine line) {
    final money = _money;
    if (money == null || line.status != BankLineStatus.open || !mayPaySuppliers()) return line;
    return line.copyWith(supplierMoney: line.isMoneyIn ? _refundsOf(line, money) : _waitingFor(line, money));
  }

  /// Whether [line] names [supplier] as its payer or payee, by the one rule for names.
  bool _names(StoredBankLine line, String supplier) =>
      BankBillProposal.of(line).supplierAmong([(id: supplier, name: supplier)]) != null;

  /// The bills of the payee of [line], money out, that wait and are of its amount, and the bills a credit note lowered that it pays
  /// all the same.
  BankSupplierMoney _waitingFor(StoredBankLine line, DemoBankSupplierMoney money) {
    final left = _left(line);
    if (left <= 0) return const BankSupplierMoney();
    return BankSupplierMoney(
      waitingBills: [
        for (final b in mayOpenBills() ? money.waitingBills(line.currency) : const <WaitingBill>[])
          if (b.amountCents == left && _names(line, b.supplier)) b,
      ],
      crossedBills: [
        for (final b in money.creditedBills(line.currency))
          if (left > b.remainingCents && (left == b.payableCents || _names(line, b.supplier))) b,
      ],
    );
  }

  /// The refunds [line], money in, carries, and the credits it could pay back, the payer's first.
  BankSupplierMoney _refundsOf(StoredBankLine line, DemoBankSupplierMoney money) {
    final (carried, left) = (line.supplierMoney.refunds, _left(line));
    bool fits(SupplierCredit c) => carried.isEmpty
        ? _names(line, c.supplierName ?? '') || c.leftCents == left
        : carried.first.supplier == c.supplierName;
    final offered = [
      for (final c in money.credits())
        if (c.leftCents > 0 && c.currency == line.currency && fits(c)) _offer(line, c, left),
    ];
    return BankSupplierMoney(
      refunds: carried,
      leftCents: left,
      credits: [...offered.where((c) => c.payer), ...offered.where((c) => !c.payer)],
    );
  }

  /// The credit [c] as [line] could pay it back with the [left] it has.
  SupplierRefund _offer(StoredBankLine line, SupplierCredit c, int left) => SupplierRefund(
    creditId: c.creditId ?? '',
    supplier: c.supplierName ?? '',
    reference: c.reference,
    amountCents: c.leftCents < left ? c.leftCents : left,
    payer: _names(line, c.supplierName ?? ''),
  );

  /// What is still free of [line].
  int _left(StoredBankLine line) => line.isMoneyIn
      ? line.amountCents - line.supplierMoney.refunds.fold(0, (sum, r) => sum + r.amountCents)
      : line.leftCents;

  /// Refused for who may not pay suppliers, as on the server.
  void _requireRight() {
    if (!mayPaySuppliers()) throw _refusal(DkCode.dkn01, 'you may not do this for the bank statements');
  }

  /// The status when [requestId] did [asked] before; null when it is new.
  BankLineStatus? _doneBefore(String lineId, String requestId, String asked) {
    final before = _refundRequests[requestId];
    if (before == null) return null;
    if (before != asked) {
      throw _refusal(PgCode.invalidParameterValue, 'this request id was already used for a different request');
    }
    return lineOf(lineId).status;
  }

  /// The refusal [code] of a refund on [line] that the closed books keep as it is, with the server's detail.
  PostgrestException _closedPeriod(String code, StoredBankLine line) => _refusal(
    code,
    'this refund is dated inside a closed period of the books',
    '{"day": "${line.valueDate.toIso8601String().substring(0, 10)}", "what": "refund"}',
  );

  /// Whether [line] is dated inside a closed period of the books.
  bool _closed(StoredBankLine line) => switch (booksClosedThrough) {
    null => false,
    final last => !line.valueDate.isAfter(DateTime.utc(last.year, last.month, last.day)),
  };

  @override
  Future<BankLineStatus?> matchSupplierCredit(
    String lineId, {
    required String creditId,
    required String requestId,
  }) async {
    _requireRight();
    final asked = 'match $lineId $creditId';
    if (_doneBefore(lineId, requestId, asked) case final s?) return s;
    final line = lineOf(lineId);
    if (!line.isMoneyIn) {
      throw _refusal(DkCode.dkb02, 'money out is no refund of a supplier', '{"field": "line", "reason": "money_out"}');
    }
    if (line.status != BankLineStatus.open || line.booked.entries.isNotEmpty || line.tillMoney.carries) {
      throw _refusal(DkCode.dkb01, 'this movement is not open', '{"field": "line", "reason": "not_open"}');
    }
    final credit = _money?.credits().where((c) => c.creditId == creditId).firstOrNull;
    if (credit == null) {
      throw _refusal(DkCode.dkb02, 'unknown supplier credit', '{"field": "credit", "reason": "unknown"}');
    }
    if (credit.currency != line.currency) {
      throw _refusal(
        DkCode.dkb02,
        'the credit is in another currency than the movement',
        '{"field": "currency", "reason": "not_the_credits"}',
      );
    }
    final carried = line.supplierMoney.refunds;
    if (carried.any((r) => r.supplier != credit.supplierName)) {
      throw _refusal(
        DkCode.dkb02,
        'this movement carries the refund of another supplier',
        '{"field": "credit", "reason": "another_supplier"}',
      );
    }
    if (credit.leftCents <= 0) {
      throw _refusal(DkCode.dkb02, 'nothing is left of this credit', '{"field": "credit", "reason": "nothing_left"}');
    }
    if (_closed(line)) throw _closedPeriod(DkCode.dkb08, line);
    final left = _left(line);
    final cents = credit.leftCents < left ? credit.leftCents : left;
    _money!.refund(lineId, creditId, cents);
    _refundRequests[requestId] = asked;
    return changeLine(
      lineId,
      (l) => l.copyWith(
        status: cents == left ? BankLineStatus.matched : BankLineStatus.open,
        supplierMoney: BankSupplierMoney(
          leftCents: left - cents,
          refunds: [
            ...carried,
            SupplierRefund(
              creditId: creditId,
              supplier: credit.supplierName ?? '',
              reference: credit.reference,
              amountCents: cents,
              refundId: newId('supplier-refund'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Future<BankLineStatus?> unmatchSupplierCredit(
    String lineId, {
    required String reason,
    required String requestId,
  }) async {
    _requireRight();
    final asked = 'unmatch $lineId ${reason.trim()}';
    if (_doneBefore(lineId, requestId, asked) case final s?) return s;
    if (reason.trim().isEmpty) {
      throw _refusal(DkCode.dkb02, 'state why the match is undone', '{"field": "reason", "reason": "required"}');
    }
    final line = lineOf(lineId);
    if (line.supplierMoney.refunds.isEmpty) {
      throw _refusal(
        DkCode.dkb01,
        'this movement carries no refund of a supplier',
        '{"field": "line", "reason": "no_refund"}',
      );
    }
    if (_closed(line)) throw _closedPeriod(DkCode.dkb06, line);
    _money?.takeBack(lineId);
    _refundRequests[requestId] = asked;
    return changeLine(lineId, (l) => l.copyWith(status: BankLineStatus.open, supplierMoney: const BankSupplierMoney()));
  }

  /// Refuses another decision on the movement [lineId] while it carries a supplier's refund, cash of a till, or an
  /// entry and no payment of a customer: what takes the whole movement has no place beside a cost or an income.
  void requireNoRefund(String lineId) {
    if (lineOf(lineId).booked.entries.isNotEmpty && receiptsOf(lineOf(lineId)).isEmpty) {
      throw _refusal(DkCode.dkb01, 'this movement carries a cost or an income: undo that first');
    }
    if (lineOf(lineId).supplierMoney.refunds.isNotEmpty) {
      throw _refusal(DkCode.dkb01, 'this movement carries the refund of a supplier: undo that first');
    }
    if (lineOf(lineId).tillMoney.carries) {
      throw _refusal(DkCode.dkb01, 'this movement carries money brought from the till: undo that first');
    }
  }

  @override
  Future<BankLineStatus?> takeAsPayment(String lineId, {required String memberId, required String requestId}) async {
    requireNoRefund(lineId);
    return super.takeAsPayment(lineId, memberId: memberId, requestId: requestId);
  }

  @override
  Future<BankLineStatus?> linkPayout(String lineId, {required String payoutId, required String requestId}) async {
    requireNoRefund(lineId);
    return super.linkPayout(lineId, payoutId: payoutId, requestId: requestId);
  }

  @override
  Future<BankLineStatus?> setAside(
    String lineId, {
    required BankSetAsideKind kind,
    required String note,
    required String requestId,
  }) async {
    requireNoRefund(lineId);
    return super.setAside(lineId, kind: kind, note: note, requestId: requestId);
  }

  @override
  Future<BankLineStatus?> attachDeclared(
    String lineId, {
    required String paymentLedgerId,
    required String requestId,
  }) async {
    requireNoRefund(lineId);
    return super.attachDeclared(lineId, paymentLedgerId: paymentLedgerId, requestId: requestId);
  }

  @override
  Future<BankLineStatus?> pairLines(String lineId, {required String otherLineId, required String requestId}) async {
    requireNoRefund(lineId);
    requireNoRefund(otherLineId);
    return super.pairLines(lineId, otherLineId: otherLineId, requestId: requestId);
  }
}
