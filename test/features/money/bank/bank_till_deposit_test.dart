// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Cash of a till on the bank page: the closing that stands out suggested and
// matched with one press, any other one chosen, the rest booked as income, the
// match undone with a reason, and a refusal that changes nothing; on a phone
// and at a desk.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_till_deposit_dialog.dart' show BankTillDepositTile;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../support/supplier_refund_bank.dart';

/// Two closings on their way: 500.00 of the front counter, 300.00 of the bar.
final _sent = [
  TillDeposit(sessionId: 's1', till: 'Front counter', day: DateTime.utc(2026, 11, 2), amountCents: 50000),
  TillDeposit(sessionId: 's2', till: 'Bar', day: DateTime.utc(2026, 11), amountCents: 30000),
];

/// A bank with three movements in: 500.00, 620.00 and 100.00.
Future<FakeBankStatementRepository> _tillBank({bool withTill = true}) async {
  final bank = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 11, 5));
  if (withTill) bank.tillCash = () => _sent;
  BankLine line(int n, int cents) => BankLine(
    position: n, bookingDate: DateTime.utc(2026, 11, 3), valueDate: DateTime.utc(2026, 11, 3), amountCents: cents,
    currency: 'EUR', transactionId: 'T$n', counterpartyName: 'Cash desk', remittance: 'Deposit $n',
  );
  await bank.importStatement(
    'ws-1',
    statement: BankStatement(
      format: BankFileFormat.camt054, account: 'FR7630006000011234567890189', currency: 'EUR',
      lines: [line(1, 50000), line(2, 62000), line(3, 10000)],
    ),
    sourceSha256: 'd' * 64,
    fileName: 'deposits.xml',
  );
  return bank;
}

void main() {
  late FakeBankStatementRepository bank;

  setUp(() async => bank = await _tillBank());

  Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

  Future<void> press(WidgetTester tester, String key) async {
    final control = find.byKey(ValueKey(key));
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  test('the server says what a movement carries and what it could be', () {
    final line = StoredBankLine.fromJson({
      'id': 'l1', 'position': 1, 'booking_date': '2026-11-03', 'value_date': '2026-11-03', 'amount_cents': 62000,
      'currency': 'EUR', 'status': 'open',
      'till_deposits': [
        {'match_id': 'm1', 'session_id': 's1', 'till': 'Front counter', 'day': '2026-11-02', 'amount_cents': 50000},
      ],
      'till_deposit_candidates': [
        {'session_id': 's2', 'till': 'Bar', 'day': '2026-11-01', 'left_cents': 30000, 'amount_cents': 12000, 'suggested': false},
      ],
    })!;
    expect(line.tillMoney.deposits.single.matchId, 'm1');
    expect(line.leftBesideTillCents, 12000);
    expect(line.tillMoney.candidates.single.leftCents, 30000);
    expect(line.tillMoney.suggested, isNull);
    expect(line.tillMoney.goesOn, isTrue);
  });

  test('a closing arrives in parts and never twice, and beside it stands nothing but an income', () async {
    final [exact, large, small] = [for (final n in [1, 2, 3]) await refundLine(bank, n)];
    expect(exact.tillMoney.suggested?.sessionId, 's1');
    expect(await bank.matchTillDeposit(small.id, sessionId: 's2', requestId: 'r1'), BankLineStatus.matched);
    expect(await bank.matchTillDeposit(small.id, sessionId: 's2', requestId: 'r1'), BankLineStatus.matched);
    expect((await refundLine(bank, 1)).tillMoney.candidates.map((d) => d.leftCents), [50000, 20000]);
    expect(await bank.matchTillDeposit(large.id, sessionId: 's1', requestId: 'r2'), BankLineStatus.open);
    await expectLater(bank.matchTillDeposit(exact.id, sessionId: 's1', requestId: 'r3'), refused(DkCode.dkb02));
    await expectLater(
      bank.setAside(large.id, kind: BankSetAsideKind.other, note: '', requestId: 'r4'),
      refused(DkCode.dkb01),
    );
    expect(await bank.bookLine(large.id, note: '', requestId: 'r5'), isNotNull);
    final booked = await refundLine(bank, 2);
    expect((booked.status, booked.booked.entries.single.amountCents), (BankLineStatus.matched, 12000));
    bank.booksClosedThrough = DateTime(2026, 11, 30);
    await expectLater(bank.unmatchTillDeposit(small.id, reason: 'wrong', requestId: 'r6'), refused(DkCode.dkb06));
    bank
      ..booksClosedThrough = null
      ..mayUnmatch = () => false;
    await expectLater(bank.unmatchTillDeposit(small.id, reason: 'wrong', requestId: 'r7'), refused(DkCode.dkn01));
  });

  for (final width in [390.0, 1440.0]) {
    Future<void> open(WidgetTester tester) => pumpRefundPage(tester, bank, width: width);

    testWidgets('at $width the closing that fits is suggested, pressed, and undone with a reason', (tester) async {
      await open(tester);
      await tapRefundLine(tester, bank, 1);
      expect((await refundLine(bank, 1)).status, BankLineStatus.open, reason: 'a suggestion is not a match');
      expect(find.text('Suggested: the amount and the day fit'), findsOneWidget);
      await press(tester, 'bank-till-deposit-s1');
      expect((await refundLine(bank, 1)).status, BankLineStatus.matched);
      expect(find.textContaining('Cash from Front counter, '), findsWidgets);
      await tapRefundLine(tester, bank, 1);
      await tester.enterText(find.byKey(const ValueKey('bank-undo-reason')), 'the other counter');
      await press(tester, 'bank-undo-confirm');
      expect((await refundLine(bank, 1)).status, BankLineStatus.open);
    });

    testWidgets('at $width another closing is chosen among the ends, and the rest is only an income', (tester) async {
      await open(tester);
      await tapRefundLine(tester, bank, 2);
      expect(find.byType(BankTillDepositTile), findsNothing, reason: 'none stands out');
      await press(tester, width > 1000 ? 'bank-other-end' : 'bank-not-invoice');
      await press(tester, 'bank-match-as-till-deposit');
      await press(tester, 'bank-till-deposit-s1');
      expect((await refundLine(bank, 2)).tillMoney.depositedCents, 50000);
      // the movement stays in hand: what is left of it could be the other closing
      expect(find.byKey(const ValueKey('bank-till-carried-s1')), findsOneWidget);
      await press(tester, 'bank-till-else');
      expect(find.byKey(const ValueKey('bank-ends')), findsOneWidget);
      for (final end in ['bank-match-as-payment', 'bank-match-set-aside', 'bank-match-as-till-deposit']) {
        expect(find.byKey(ValueKey(end)), findsNothing, reason: end);
      }
      await press(tester, 'bank-ends-book');
      final line = await refundLine(bank, 2);
      expect((line.status, line.booked.entries.single.amountCents), (BankLineStatus.matched, 12000));
    });

    testWidgets('at $width a refusal changes nothing, and the closing can be chosen again', (tester) async {
      await open(tester);
      await tapRefundLine(tester, bank, 1);
      bank.booksClosedThrough = DateTime(2026, 11, 30);
      await press(tester, 'bank-till-deposit-s1');
      expect((await refundLine(bank, 1)).tillMoney.carries, isFalse);
      bank.booksClosedThrough = null;
      if (find.byKey(const ValueKey('bank-till-deposit-s1')).evaluate().isEmpty) await tapRefundLine(tester, bank, 1);
      await press(tester, 'bank-till-deposit-s1');
      expect((await refundLine(bank, 1)).status, BankLineStatus.matched);
    });

    testWidgets('at $width a business without a till is asked nothing new', (tester) async {
      bank = await _tillBank(withTill: false);
      await open(tester);
      await tapRefundLine(tester, bank, 1);
      expect(find.text('Cash brought from a till?'), findsNothing);
      await press(tester, width > 1000 ? 'bank-other-end' : 'bank-not-invoice');
      expect(find.byKey(const ValueKey('bank-match-as-till-deposit')), findsNothing);
    });
  }
}
