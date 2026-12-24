// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's money on the bank page: a refund matched with one click and
// undone with a reason, a refusal that changes nothing, and a bill on hold
// named with the way to it; on a phone and at a desk.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_line_ends.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/bank_supplier_refunds.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/supplier_credit.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// One credit of 97.59 and one held bill of 49.90, both of Fibre Nord.
class _Purchases implements DemoBankBills, DemoBankSupplierMoney {
  final back = <String, int>{};

  @override
  List<SupplierCredit> credits() => [
    SupplierCredit(
      purchaseId: 'n1', reference: 'GS-7', billId: 'b1', currency: 'EUR', appliedCents: 0, creditId: 'c1',
      owedCents: 9759, leftCents: 9759 - back.values.fold(0, (a, b) => a + b), supplierId: 's1', supplierName: 'Fibre Nord',
    ),
  ];

  @override
  List<WaitingBill> waitingBills(String currency) => const [
    WaitingBill(purchaseId: 'b2', supplier: 'Fibre Nord', reference: 'FN-9', amountCents: 4990,
        state: WaitingBillState.held, holdReason: 'variance'),
  ];

  @override
  void refund(String lineId, String creditId, int cents) => back[lineId] = cents;

  @override
  void takeBack(String lineId) => back.remove(lineId);

  @override
  List<BillCandidate> openBills(String currency) => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeBankStatementRepository bank;
  late String statementId;

  BankLine line(int n, int cents, String payer) => BankLine(
    position: n, bookingDate: DateTime.utc(2026, 11, 3), valueDate: DateTime.utc(2026, 11, 3), amountCents: cents,
    currency: 'EUR', transactionId: 'T$n', counterpartyName: payer, remittance: 'Line $n',
  );

  setUp(() async {
    bank = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 11, 5))..bills = _Purchases();
    statementId = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054, account: 'FR7630006000011234567890189', currency: 'EUR',
        lines: [line(1, 9759, 'FIBRE NORD'), line(2, 12000, 'Fibre Nord'), line(3, -4990, 'Fibre Nord')],
      ),
      sourceSha256: 'f' * 64,
      fileName: 'refunds.xml',
    )).statementId;
  });

  Future<StoredBankLine> lineAt(int n) async => (await bank.fetchLines(statementId)).firstWhere((l) => l.position == n);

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
    Future<void> open(WidgetTester tester) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final statement = (await bank.fetchStatements('ws-1')).single;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bankStatementRepositoryProvider.overrideWithValue(bank),
            invoicesProvider.overrideWith((ref) async => const []),
            invoiceMatchesProvider.overrideWith((ref) async => const {}),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: BankLinesView(
                workspaceId: 'ws-1', statement: statement, canMatch: true, canReconcile: true, canRecordBill: true,
                panes: width > 1000, onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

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
