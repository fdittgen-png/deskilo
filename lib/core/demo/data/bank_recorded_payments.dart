// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Payouts of a payment service that hold payments recorded by hand on the Demo's bank, with the rules and the refusals of
// match_bank_line_recorded_v1 and unmatch_bank_line_recorded_v1.
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../codes/dk_code.dart';
import 'bank_line_entries.dart';
import 'bank_line_receipts.dart';
import 'bank_till_cards.dart';
import 'bank_unmatch_in.dart' show demoBooksClosedOn;
import 'demo_bank_domain.dart';
import 'demo_events_domain.dart';

/// The paid bills of a Demo space for bank charges, in which the fee of a payout may already be in the books.
abstract interface class DemoBankFeeBills {
  /// The paid bills for bank charges in [currency], each with its whole amount and the allocations that paid it.
  List<({FeeBill bill, Set<String> allocations})> feeBills(String currency);
}

/// The payments recorded by hand on the Demo's bank movements.
mixin DemoBankRecordedPayments on DemoBankTillCards, DemoBankLineEntries {
  /// Payments recorded by hand before the Demo's ledger begins.
  final recordedPayments = <RecordedPayment>[];

  /// The largest share of the payments that is proposed as a fee, as the setting of the business says.
  int payoutFeePercent = 10;

  final _payoutRequests = <String, String>{};

  /// What the bill [id] still has of its amount [cents], less what other payouts use of it.
  int _leftOfBill(String id, int cents) => allLines
      .map((l) => l.tillMoney.recorded.feeBill)
      .where((b) => b != null && b.purchaseId == id)
      .fold(cents, (left, b) => left - b!.leftCents);

  /// The paid bills for bank charges that no movement paid, with what no payout used of them.
  List<FeeBill> _openFeeBills() {
    final byBank = billsPaid.keys.toSet();
    return [
      if (bills case final DemoBankFeeBills source)
        for (final (:bill, :allocations) in source.feeBills(tillCurrency()))
          if (_leftOfBill(bill.purchaseId, bill.leftCents) case final left
              when left > 0 && allocations.intersection(byBank).isEmpty)
            FeeBill(
              purchaseId: bill.purchaseId,
              leftCents: left,
              day: bill.day,
              supplier: bill.supplier,
              reference: bill.reference,
            ),
    ];
  }

  /// The payments recorded by hand, but never cash, that no movement brought yet, the oldest first.
  List<RecordedPayment> _openRecorded() {
    final taken = {
      for (final l in allLines) ...[for (final p in l.tillMoney.recorded.payments) p.id, ...receiptsOf(l)],
    };
    return [
      for (final p in [...recordedPayments, ..._fromLedger()])
        if (!taken.contains(p.id) && !money.movedCredits.containsKey(p.id)) p,
    ]..sort((a, b) => a.paidOn.compareTo(b.paidOn));
  }

  /// The payments of the ledger that a person recorded: each has its request, which says how it was paid.
  Iterable<RecordedPayment> _fromLedger() sync* {
    for (final e in money.eventRepository?.events ?? const <WorkspaceEvent>[]) {
      final method = '${e.payload['method'] ?? ''}';
      final credit = money.ledger.where((c) => c.id == 'ledger-${e.id}').firstOrNull;
      if (e.type != EventType.payment || method == PaymentMethod.cash.wireName || credit == null) continue;
      if (credit.category != LedgerCategory.payment || credit.amountCents <= 0) continue;
      yield RecordedPayment(
        id: credit.id,
        cents: credit.amountCents,
        paidOn: credit.occurredOn ?? credit.createdAt,
        payer: memberName(credit.memberId),
        method: method,
        invoiceNumbers: [
          for (final i in money.invoices)
            if (money.invoiceMatchesStore[i.id]?.paymentLedgerId == credit.id ||
                (money.invoiceMatchPaymentsStore[i.id]?.any((p) => p.paymentLedgerId == credit.id) ?? false))
              i.number,
        ],
      );
    }
  }

  bool _isWhole(StoredBankLine line) =>
      line.status == BankLineStatus.open && receiptsOf(line).isEmpty && leftOnLine(line) == line.amountCents;

  /// [line] with the payments recorded by hand it could hold; none where something was decided on it already.
  StoredBankLine withRecordedPayments(StoredBankLine line) {
    final recorded = line.tillMoney.recorded;
    final day = line.bookingDate.isAfter(line.valueDate) ? line.bookingDate : line.valueDate;
    final open = line.isMoneyIn && _isWhole(line) && line.currency == tillCurrency() && mayUnmatch();
    bool near(DateTime d) => d.difference(day).inDays.abs() <= cardDaysOffered();
    return line.copyWith(
      tillMoney: line.tillMoney.withRecorded(BankRecordedPayments(
        payments: recorded.payments,
        feeBill: recorded.feeBill,
        candidates: [if (open) for (final p in _openRecorded()) if (!p.paidOn.isAfter(day) && near(p.paidOn)) p],
        feeBills: [if (open) for (final b in _openFeeBills()) if (near(b.day)) b],
        feePercent: payoutFeePercent,
      )),
    );
  }

  /// The movement [lineId] for who matches money in, and whether [requestId] did [asked] to it before.
  ({StoredBankLine line, bool done}) _payoutAsked(String lineId, String requestId, String asked) {
    if (!mayUnmatch()) demoBankRefuse(DkCode.dkn01, 'you may not do this for the bank statements');
    final before = _payoutRequests[requestId];
    if (before != null && before != asked) {
      demoBankRefuse(DkCode.dkg30, 'this request id was already used for a different request');
    }
    return (line: lineOf(lineId), done: before != null);
  }

  /// Refuses with [code] for [reason] of [field], as the server's detail names them.
  Never _refusePayout(String code, String field, String reason, [Map<String, Object?> more = const {}]) =>
      demoBankRefuse(code, 'recorded payments: $field $reason', detail: {'field': field, 'reason': reason, ...more});

  void _requirePayout(StoredBankLine line) {
    if (!line.isMoneyIn) _refusePayout(DkCode.dkb02, 'line', 'money_out');
    if (!_isWhole(line)) _refusePayout(DkCode.dkb01, 'line', 'not_open');
    if (line.currency != tillCurrency()) _refusePayout(DkCode.dkb02, 'currency', 'not_the_business');
    if (demoBooksClosedOn(line.valueDate, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb08, 'a closed period', detail: {'what': 'recorded_payments'});
    }
  }

  @override
  Future<BankLineStatus?> matchRecordedPayments(
    String lineId, {
    required List<String> paymentIds,
    required String requestId,
    int? feeCents,
    String? feeBillId,
  }) async {
    final ids = paymentIds.toSet();
    final asked = 'match $lineId ${(ids.toList()..sort()).join(',')} $feeCents $feeBillId';
    final (:line, :done) = _payoutAsked(lineId, requestId, asked);
    if (done) return line.status;
    _requirePayout(line);
    if (ids.isEmpty) _refusePayout(DkCode.dkb02, 'payments', 'required');
    final chosen = [for (final p in _openRecorded()) if (ids.contains(p.id)) p];
    if (chosen.length != ids.length) _refusePayout(DkCode.dkb02, 'payments', 'changed');
    final sum = BankRecordedPayments.totalCents(chosen);
    final short = sum - line.amountCents;
    if (short < 0) _refusePayout(DkCode.dkb02, 'payments', 'too_much', {'open_cents': sum, 'over_cents': -short});
    final said = [feeCents, feeBillId].nonNulls.length;
    if (said != (short == 0 ? 0 : 1) || (feeCents != null && feeCents != short)) {
      _refusePayout(DkCode.dkb02, 'payments', 'difference', {'short_cents': short});
    }
    FeeBill? used;
    if (feeCents != null) {
      final charges = (await entryCategories())
          .where((c) => c.code == BuiltInExpenseCategory.bankCharges && !c.retired)
          .firstOrNull;
      if (charges == null) _refusePayout(DkCode.dkb02, 'fee', 'no_bank_charges');
      await bookLine(lineId, note: '', requestId: '$requestId:fee', categoryId: charges.id, feeCents: feeCents);
    } else if (feeBillId != null) {
      final bill = _openFeeBills().where((b) => b.purchaseId == feeBillId && b.leftCents >= short).firstOrNull;
      if (bill == null) _refusePayout(DkCode.dkb02, 'fee', 'bill_changed');
      used = FeeBill(
        purchaseId: bill.purchaseId,
        leftCents: short,
        day: bill.day,
        supplier: bill.supplier,
        reference: bill.reference,
      );
    }
    _payoutRequests[requestId] = asked;
    return changeLine(
      lineId,
      (l) => l.copyWith(
        status: BankLineStatus.matched,
        tillMoney: l.tillMoney.withRecorded(BankRecordedPayments(payments: chosen, feeBill: used)),
      ),
    );
  }

  @override
  Future<BankLineStatus?> unmatchRecordedPayments(
    String lineId, {
    required String reason,
    required String requestId,
  }) async {
    final asked = 'unmatch $lineId ${reason.trim()}';
    final (:line, :done) = _payoutAsked(lineId, requestId, asked);
    if (done) return line.status;
    if (reason.trim().isEmpty) _refusePayout(DkCode.dkb02, 'reason', 'required');
    if (!line.tillMoney.recorded.carries) _refusePayout(DkCode.dkb01, 'line', 'no_recorded_payments');
    if (demoBooksClosedOn(line.valueDate, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb06, 'a closed period', detail: {'what': 'recorded_payments'});
    }
    _payoutRequests[requestId] = asked;
    changeLine(
      lineId,
      (l) => l.copyWith(
        status: BankLineStatus.open,
        tillMoney: l.tillMoney.withRecorded(const BankRecordedPayments()),
      ),
    );
    for (final e in line.booked.entries) {
      if (e.kind == BankEntryKind.fee) {
        await unbookLine(lineId, reason: reason, requestId: '$requestId:${e.id}', entryId: e.id);
      }
    }
    return lineOf(lineId).status;
  }
}
