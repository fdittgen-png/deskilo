// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's money on the bank page: a refund matched with one click and
// undone with a reason, a refusal that changes nothing, and a bill on hold
// named with the way to it; on a phone and at a desk.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../support/supplier_refund_bank.dart';

void main() {
  late FakeBankStatementRepository bank;

  setUp(() async => bank = await refundBank());

  Future<StoredBankLine> lineAt(int n) => refundLine(bank, n);

  Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

  test('a larger movement keeps the rest, a credit is never used twice, and an undo frees both', () async {
    final large = await lineAt(2);
    expect(await bank.matchSupplierCredit(large.id, creditId: 'c1', requestId: 'r1'), BankLineStatus.open);
    expect(await bank.matchSupplierCredit(large.id, creditId: 'c1', requestId: 'r1'), BankLineStatus.open);
    expect((await lineAt(2)).supplierMoney.leftCents, 12000 - 9759);
    final exact = await lineAt(1);
    await expectLater(bank.matchSupplierCredit(exact.id, creditId: 'c1', requestId: 'r2'), refused(DkCode.dkb02));
    await expectLater(
      bank.setAside(large.id, kind: BankSetAsideKind.other, note: '', requestId: 'r3'),
      refused(DkCode.dkb01),
    );
    await expectLater(bank.unmatchSupplierCredit(large.id, reason: ' ', requestId: 'r4'), refused(DkCode.dkb02));
    bank.booksClosedThrough = DateTime(2026, 11, 30);
    await expectLater(bank.unmatchSupplierCredit(large.id, reason: 'wrong', requestId: 'r5'), refused(DkCode.dkb06));
    bank.booksClosedThrough = null;
    expect(await bank.unmatchSupplierCredit(large.id, reason: 'wrong', requestId: 'r5'), BankLineStatus.open);
    expect((await lineAt(1)).supplierMoney.credits.single.amountCents, 9759);
    bank.mayPaySuppliers = () => false;
    await expectLater(bank.matchSupplierCredit(exact.id, creditId: 'c1', requestId: 'r6'), refused(DkCode.dkn01));
  });

  for (final width in [390.0, 1440.0]) {
    Future<void> open(WidgetTester tester) => pumpRefundPage(tester, bank, width: width);

    testWidgets('at $width a refund is matched with one click and undone with a reason', (tester) async {
      await open(tester);
      final id = (await lineAt(1)).id;
      await tester.tap(find.byKey(ValueKey('bank-line-tile-$id')));
      await tester.pumpAndSettle();
      expect(find.text('Refund of Fibre Nord, credit note GS-7'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bank-refund-credit-c1')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.matched);
      expect(find.textContaining('Refund of Fibre Nord, credit note GS-7'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('bank-line-tile-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.matched, reason: 'no undo without a reason');
      await tester.enterText(find.byKey(const ValueKey('bank-undo-reason')), 'wrong note');
      await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.open);
    });

    testWidgets('at $width a bill on hold is named, and opening it comes first', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await lineAt(3)).id}')));
      await tester.pumpAndSettle();
      expect(find.textContaining('is on hold: it differs from the goods accepted'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Open the bill'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, "Record the supplier's bill"), findsOneWidget);
    });
  }
}
