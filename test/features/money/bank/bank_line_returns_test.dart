// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5286 -- a payment out that came back names its original and opens the bill
// again, on the bank's work list over the Demo's repository (the server's
// rules: pgTAP 864). A bill of 300.00 is paid by a debit on 20 Nov; 300.00
// comes back to the same account on 25 Nov, the bank's returned direct debit:
// it is proposed the debit first. Confirmed with a reason, the bill is due
// again, the payment is undone, and both lines are set aside as a payment that
// came back and name each other. A credit of 299.00 is proposed nothing and
// refused, the same request answers the same, a debit that reconciles nothing
// is paired alone, and reopening either side frees both. The proposal is a
// dialog the person confirms, with a reason, or leaves for the other decisions.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_line_ends.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_line_return_dialog.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show memberNamesProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

/// One open bill of 300.00 of a supplier, as the purchases would pay and reverse it.
class _Bills implements DemoBankBills {
  int remaining = 30000;
  int revision = 1;
  final paid = <String, int>{};

  @override
  List<BillCandidate> openBills(String currency) => [
    if (currency == 'EUR' && remaining > 0)
      BillCandidate(
        obligationId: 'bill-300',
        revision: revision,
        supplier: 'Imprimerie Nord',
        reference: 'IN-300',
        amountCents: 30000,
        remainingCents: remaining,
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
    remaining -= cents;
    revision++;
    final allocation = 'alloc-$revision';
    paid[allocation] = cents;
    return allocation;
  }

  @override
  Future<void> reverse(String allocationId, {required String reason, required String requestId}) async {
    remaining += paid.remove(allocationId)!;
    revision++;
  }
}

void main() {
  late _Bills bills;
  late FakeBankStatementRepository bank;
  late String statementId;

  BankLine line(int n, int cents, DateTime day, {BankLineKind? kind}) => BankLine(
    position: n,
    bookingDate: day,
    valueDate: day,
    amountCents: cents,
    currency: 'EUR',
    transactionId: 'T$n',
    counterpartyName: 'Imprimerie Nord',
    remittance: 'Line $n',
    kind: kind,
  );

  setUp(() async {
    bills = _Bills();
    bank = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 11, 26))..bills = bills;
    final nov20 = DateTime.utc(2026, 11, 20);
    final nov25 = DateTime.utc(2026, 11, 25);
    statementId = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          line(1, -30000, nov20, kind: BankLineKind.transfer),
          line(2, 30000, nov25, kind: BankLineKind.returnedDirectDebit),
          line(3, 29900, nov25),
          line(4, -4500, DateTime.utc(2026, 11, 10)),
          line(5, 4500, DateTime.utc(2026, 11, 12)),
        ],
      ),
      sourceSha256: 'e' * 64,
      fileName: 'returns.xml',
    )).statementId;
  });

  Future<StoredBankLine> lineAt(int position) async =>
      (await bank.fetchLines(statementId)).firstWhere((l) => l.position == position);

  Future<void> payTheBill() async {
    final debit = await lineAt(1);
    await bank.payBill(debit.id, bill: debit.billCandidates.single, requestId: 'pay-1');
  }

  group('the domain', () {
    test('a credit reads the debits it could bring back, and a line set aside as one that came back', () {
      final open = StoredBankLine.fromJson({
        'id': 'r1', 'position': 2, 'booking_date': '2026-11-25', 'value_date': '2026-11-25',
        'amount_cents': 30000, 'currency': 'EUR', 'status': 'open', 'kind': 'returnedDirectDebit',
        'return_candidates': [
          {'id': 'd1', 'statement_id': 's1', 'value_date': '2026-11-20', 'amount_cents': -30000,
           'counterparty_name': 'Imprimerie Nord', 'reconciled': true},
        ],
      })!;
      expect(open.returnCandidates.single.id, 'd1');
      expect(open.returnCandidates.single.valueDate, DateTime.utc(2026, 11, 20));
      final returned = StoredBankLine.fromJson({
        'id': 'd1', 'position': 1, 'booking_date': '2026-11-20', 'value_date': '2026-11-20',
        'amount_cents': -30000, 'currency': 'EUR', 'status': 'set_aside',
        'set_aside': {'kind': 'returned', 'note': 'the bank sent it back'},
        'paired_line': {'id': 'r1', 'statement_id': 's1', 'value_date': '2026-11-25', 'amount_cents': 30000,
                        'account': 'Current'},
      })!;
      expect(returned.setAside?.kind, BankSetAsideKind.returned);
      expect(returned.pairedLine?.id, 'r1');
      final before = StoredBankLine.fromJson({
        'id': 'r2', 'position': 2, 'booking_date': '2026-11-25', 'value_date': '2026-11-25',
        'amount_cents': 30000, 'currency': 'EUR', 'status': 'open',
      })!;
      expect(before.returnCandidates, isEmpty, reason: 'a server before 1220 proposes nothing');
    });
  });

  group('the commands, over the Demo', () {
    test('the return reopens the bill, undoes the payment and pairs the two lines', () async {
      final commands = BankImportCommands(bank);
      await payTheBill();
      expect(bills.remaining, 0);
      final debit = await lineAt(1);
      expect(debit.status, BankLineStatus.reconciled);
      final credit = await lineAt(2);
      expect(credit.returnCandidates.map((c) => c.id), [debit.id], reason: 'the debit of its account and amount');
      expect((await lineAt(3)).returnCandidates, isEmpty, reason: 'nothing of 299.00 left');
      await expectLater(
        bank.returnLine(debit.id, returnLineId: (await lineAt(3)).id, reason: 'came back', requestId: 'x1'),
        _refused(DkCode.dkb02),
      );
      expect(await commands.returnPayment(credit, original: credit.returnCandidates.single, reason: ' ', requestId: 'x2'),
          isNull, reason: 'no reason: nothing is sent');
      expect(
        await commands.returnPayment(credit, original: credit.returnCandidates.single, reason: 'refused by the bank',
            requestId: 'r1'),
        BankLineStatus.setAside,
      );
      expect(bills.remaining, 30000, reason: 'the bill is due again');
      expect(bills.paid, isEmpty, reason: 'its payment is reversed');
      expect((await lineAt(1)).pairedLine?.id, credit.id);
      expect((await lineAt(2)).pairedLine?.id, debit.id);
      expect((await lineAt(1)).setAside?.kind, BankSetAsideKind.returned);
      expect((await lineAt(1)).payments, isEmpty);
      expect(await bank.returnLine(debit.id, returnLineId: credit.id, reason: 'refused by the bank', requestId: 'r1'),
          BankLineStatus.setAside, reason: 'the same request answers the same');
      await expectLater(
        bank.returnLine((await lineAt(4)).id, returnLineId: (await lineAt(5)).id, reason: 'x', requestId: 'r1'),
        _refused(DkCode.dkg30),
      );
      await expectLater(
        bank.returnLine(debit.id, returnLineId: (await lineAt(3)).id, reason: 'again', requestId: 'r2'),
        _refused(DkCode.dkb02),
        reason: 'another amount, whatever the line',
      );
    });

    test('money in that carries a refund of a supplier brings back no payment', () async {
      final debit = await lineAt(4);
      final credit = await lineAt(5);
      bank.changeLine(credit.id, (l) => l.copyWith(supplierMoney: const BankSupplierMoney(
        refunds: [SupplierRefund(creditId: 'c1', supplier: 'Fibre Nord', reference: 'GS-7', amountCents: 1000)],
        leftCents: 3500,
      )));
      await expectLater(
        bank.returnLine(debit.id, returnLineId: credit.id, reason: 'came back', requestId: 'x1'),
        _refused(DkCode.dkb01),
      );
      expect((await lineAt(5)).returnCandidates, isEmpty, reason: 'no payment is offered for it either');
      expect((await lineAt(4)).status, BankLineStatus.open);
    });

    test('a debit that reconciles nothing is paired alone; reopening either side frees both', () async {
      final commands = BankImportCommands(bank);
      final credit = await lineAt(5);
      expect(credit.returnCandidates.single.id, (await lineAt(4)).id);
      expect(await commands.returnPayment(credit, original: credit.returnCandidates.single, reason: 'no such account',
          requestId: 'r1'), BankLineStatus.setAside);
      expect((await lineAt(4)).pairedLine?.id, credit.id);
      expect(bills.remaining, 30000, reason: 'nothing was paid, nothing is reversed');
      expect(await commands.reopen(await lineAt(4), reason: 'not a return', requestId: 'o1'), BankLineStatus.open);
      expect((await lineAt(5)).status, BankLineStatus.open, reason: 'the credit is freed too');
      expect((await lineAt(5)).returnCandidates, isNotEmpty);
    });
  });

  group('on the work list', () {
    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      final statement = (await bank.fetchStatements('ws-1')).single;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bankStatementRepositoryProvider.overrideWithValue(bank),
            invoicesProvider.overrideWith((ref) async => const []),
            invoiceMatchesProvider.overrideWith((ref) async => const {}),
            memberNamesProvider.overrideWith((ref) async => const {}),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: BankLinesView(workspaceId: 'ws-1', statement: statement, canMatch: true, canReconcile: true),
            ),
          ),
        ),
      );
      await _settle(tester);
    }

    Future<void> tapLine(WidgetTester tester, int position) async {
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await lineAt(position)).id}')));
      await _settle(tester);
    }

    testWidgets('the returned direct debit is proposed its original first, and confirmed with a reason', (tester) async {
      await payTheBill();
      await pump(tester);
      await tapLine(tester, 2);
      expect(find.text('A payment that came back?'), findsOneWidget);
      final debit = await lineAt(1);
      expect(find.byKey(ValueKey('bank-return-${debit.id}')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bank-return-confirm')));
      await _settle(tester);
      expect(find.text('Say why the payment came back'), findsOneWidget, reason: 'a reason is required');
      await tester.enterText(find.byKey(const ValueKey('bank-return-reason')), 'refused by the bank');
      await tester.tap(find.byKey(const ValueKey('bank-return-confirm')));
      await _settle(tester);
      expect((await lineAt(2)).pairedLine?.id, debit.id);
      expect(bills.remaining, 30000);
      expect(find.textContaining('Came back on'), findsOneWidget);
      expect(find.textContaining('Return of the payment of'), findsOneWidget);
    });

    testWidgets('deciding otherwise leads to the decisions of money in; cancelling sends nothing', (tester) async {
      await pump(tester);
      await tapLine(tester, 2);
      await tester.tap(find.byKey(const ValueKey('bank-return-cancel')));
      await _settle(tester);
      expect((await lineAt(2)).status, BankLineStatus.open);
      await tapLine(tester, 2);
      await tester.tap(find.byKey(const ValueKey('bank-return-else')));
      await _settle(tester);
      expect(find.text('A payment that came back?'), findsNothing);
      expect((await lineAt(2)).status, BankLineStatus.open);
    });
  });

  group('the proposal dialog', () {
    testWidgets('answers the chosen debit with the reason, nothing to decide otherwise, null when cancelled',
        (tester) async {
      final answers = <BankReturnChoice?>[];
      final line = StoredBankLine(
        id: 'r1',
        position: 2,
        bookingDate: DateTime.utc(2026, 11, 25),
        valueDate: DateTime.utc(2026, 11, 25),
        amountCents: 30000,
        currency: 'EUR',
        status: BankLineStatus.open,
        returnCandidates: [
          BankPairLine(id: 'd1', statementId: 's1', valueDate: DateTime.utc(2026, 11, 20), amountCents: -30000,
              account: ''),
          BankPairLine(id: 'd2', statementId: 's1', valueDate: DateTime.utc(2026, 11, 2), amountCents: -30000,
              account: ''),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => answers.add(await showBankReturnDialog(context, line)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      Future<void> answer(String key) async {
        await tester.tap(find.text('open'));
        await _settle(tester);
        await tester.tap(find.byKey(ValueKey(key)));
        await _settle(tester);
      }

      await tester.tap(find.text('open'));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('bank-return-d2')));
      await tester.enterText(find.byKey(const ValueKey('bank-return-reason')), 'account closed');
      await tester.tap(find.byKey(const ValueKey('bank-return-confirm')));
      await _settle(tester);
      await answer('bank-return-else');
      await answer('bank-return-cancel');
      expect(
        answers.map((a) => a == null ? 'kept' : a.original == null ? 'otherwise' : '${a.original!.id}:${a.reason}'),
        ['d2:account closed', 'otherwise', 'kept'],
      );
    });
  });
}

/// The work list's dialogs open and close by animation: one settle each.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle();
