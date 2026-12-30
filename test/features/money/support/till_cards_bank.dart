// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A Demo bank whose movements pay the card sales of the tills.
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';

/// Saturday 420.00 and Sunday 310.00 at the front counter.
final cardWeekend = [
  TillCardDay(day: DateTime.utc(2026, 10, 31), cents: 42000, tillId: 't1', till: 'Front counter'),
  TillCardDay(day: DateTime.utc(2026, 11), cents: 31000, tillId: 't1', till: 'Front counter'),
];

/// A bank that behaves as somebody else or the network makes it: [before] runs ahead of each match, [loseAnswer] drops
/// the answer of the next one after it was saved.
class CardsBank extends FakeBankStatementRepository {
  CardsBank() : super(money: DemoMoney(), today: DateTime.utc(2026, 11, 5));

  Future<void> Function()? before;
  bool loseAnswer = false;

  /// The request ids the matches came with.
  final requests = <String>[];

  @override
  Future<BankLineStatus?> matchTillCards(
    String lineId, {
    required List<TillCardDay> days,
    required bool restOpen,
    required String requestId,
    int? feeCents,
  }) async {
    final first = before;
    before = null;
    await first?.call();
    requests.add(requestId);
    final status = await super.matchTillCards(lineId, days: days, restOpen: restOpen, requestId: requestId, feeCents: feeCents);
    if (!loseAnswer) return status;
    loseAnswer = false;
    throw Exception('connection closed');
  }
}

/// The bank with one movement in for each of [amounts], of Monday, and the card sales of [days].
Future<CardsBank> cardsBank(List<int> amounts, {List<TillCardDay>? days}) async {
  final bank = CardsBank()
    ..tillCardSales = (() => days ?? cardWeekend)
    ..entryCategories = () async => const [
      ExpenseCategory(id: 'k1', code: BuiltInExpenseCategory.bankCharges, label: '', sortOrder: 1, builtIn: true, retired: false),
    ];
  await bank.importStatement(
    'ws-1',
    statement: BankStatement(
      format: BankFileFormat.camt054, account: 'FR7630006000011234567890189', currency: 'EUR',
      lines: [
        for (final (i, cents) in amounts.indexed)
          BankLine(
            position: i + 1, bookingDate: DateTime.utc(2026, 11, 2), valueDate: DateTime.utc(2026, 11, 2),
            amountCents: cents, currency: 'EUR', transactionId: 'K$i', counterpartyName: 'Card terminal',
            remittance: 'Cards $i',
          ),
      ],
    ),
    sourceSha256: 'c' * 64,
    fileName: 'cards.xml',
  );
  return bank;
}
