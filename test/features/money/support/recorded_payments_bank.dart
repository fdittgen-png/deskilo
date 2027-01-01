// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A Demo bank whose movements pay out payments recorded by hand.
import 'package:deskilo/core/demo/data/bank_recorded_payments.dart' show DemoBankFeeBills;
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';

import 'supplier_refund_bank.dart' show RefundPurchases;

/// 78.20 and 60.00 by PayPal on Thursday and Friday, 50.00 by cheque between them.
final payoutPayments = [
  RecordedPayment(id: 'p1', cents: 7820, paidOn: DateTime.utc(2026, 10, 29), payer: 'Studio Lumen', method: 'paypal', invoiceNumbers: const ['F4']),
  RecordedPayment(id: 'p2', cents: 5000, paidOn: DateTime.utc(2026, 10, 29), payer: 'Karim', method: 'cheque'),
  RecordedPayment(id: 'p3', cents: 6000, paidOn: DateTime.utc(2026, 10, 30), payer: 'Atelier Nord', method: 'paypal', invoiceNumbers: const ['F5']),
];

/// A space whose paid bills for bank charges are [fees].
class _FeePurchases extends RefundPurchases implements DemoBankFeeBills {
  _FeePurchases(this.fees);

  final List<FeeBill> fees;

  @override
  List<({FeeBill bill, Set<String> allocations})> feeBills(String currency) => [
    for (final bill in fees) (bill: bill, allocations: const {}),
  ];
}

/// A bank that behaves as somebody else or the network makes it: [before] runs ahead of each match, [loseAnswer] drops
/// the answer of the next one after it was saved.
class PayoutBank extends FakeBankStatementRepository {
  PayoutBank() : super(money: DemoMoney(), today: DateTime.utc(2026, 11, 5));

  Future<void> Function()? before;
  bool loseAnswer = false;

  /// The request ids the matches came with.
  final requests = <String>[];

  @override
  Future<BankLineStatus?> matchRecordedPayments(
    String lineId, {
    required List<String> paymentIds,
    required String requestId,
    int? feeCents,
    String? feeBillId,
  }) async {
    final first = before;
    before = null;
    await first?.call();
    requests.add(requestId);
    final status = await super.matchRecordedPayments(
      lineId, paymentIds: paymentIds, requestId: requestId, feeCents: feeCents, feeBillId: feeBillId,
    );
    if (!loseAnswer) return status;
    loseAnswer = false;
    throw Exception('connection closed');
  }
}

/// The bank with one movement in of PayPal for each of [amounts], of Monday, [payments] recorded by hand and the paid
/// bills [fees] for bank charges.
Future<PayoutBank> payoutBank(List<int> amounts, {List<RecordedPayment>? payments, List<FeeBill> fees = const []}) async {
  final bank = PayoutBank()
    ..bills = _FeePurchases(fees)
    ..entryCategories = () async => const [
      ExpenseCategory(id: 'k1', code: BuiltInExpenseCategory.bankCharges, label: '', sortOrder: 1, builtIn: true, retired: false),
    ];
  bank.recordedPayments.addAll(payments ?? payoutPayments);
  await bank.importStatement(
    'ws-1',
    statement: BankStatement(
      format: BankFileFormat.camt054, account: 'FR7630006000011234567890189', currency: 'EUR',
      lines: [
        for (final (i, cents) in amounts.indexed)
          BankLine(
            position: i + 1, bookingDate: DateTime.utc(2026, 11, 2), valueDate: DateTime.utc(2026, 11, 2),
            amountCents: cents, currency: 'EUR', transactionId: 'P$i', counterpartyName: 'PayPal Europe',
            remittance: 'Payout $i',
          ),
      ],
    ),
    sourceSha256: 'd' * 64,
    fileName: 'payouts.xml',
  );
  return bank;
}
