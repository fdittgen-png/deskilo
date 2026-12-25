// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5202 -- one movement out pays several bills, one after the other, over the Demo's repository (the server's rules:
// pgTAP 859): each payment takes what is left of the movement or of the bill, the work list says how much is left
// between the two, and the undo of one payment leaves the other. #5201 -- a debit with nothing to match offers to
// record the supplier's bill, for who captures bills; the bill dialog proposes the debit's amount, day and text and
// leaves the reference empty. Refusals and replays beside every success.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_line_ends.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_out_review.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_review_sending.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Two open bills of one supplier, 80.00 and 40.00, as the purchases would pay and reverse them.
class _Bills implements DemoBankBills {
  final remaining = {'bill-80': 8000, 'bill-40': 4000};
  final revisions = {'bill-80': 1, 'bill-40': 1};
  final paid = <String, ({String bill, int cents})>{};

  @override
  List<BillCandidate> openBills(String currency) => [
    for (final MapEntry(key: id, value: left) in remaining.entries)
      if (currency == 'EUR' && left > 0)
        BillCandidate(
          obligationId: id,
          revision: revisions[id]!,
          supplier: 'Telecom Nord',
          reference: id == 'bill-80' ? 'TN-80' : 'TN-40',
          amountCents: id == 'bill-80' ? 8000 : 4000,
          remainingCents: left,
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
    final id = bill.obligationId;
    if (bill.revision != revisions[id]) throw StateError('stale revision');
    if (cents > remaining[id]!) throw StateError('the amount exceeds what remains of the payable');
    remaining[id] = remaining[id]! - cents;
    revisions[id] = revisions[id]! + 1;
    final allocation = 'alloc-$id-${revisions[id]}';
    paid[allocation] = (bill: id, cents: cents);
    return allocation;
  }

  @override
  Future<void> reverse(String allocationId, {required String reason, required String requestId}) async {
    final p = paid.remove(allocationId)!;
    remaining[p.bill] = remaining[p.bill]! + p.cents;
    revisions[p.bill] = revisions[p.bill]! + 1;
  }
}

void main() {
  late FakeBankStatementRepository bank;
  late _Bills bills;
  late String statementId;

  BankLine line(int n, int cents, {String payer = ''}) => BankLine(
    position: n,
    bookingDate: DateTime.utc(2026, 11, 3),
    valueDate: DateTime.utc(2026, 11, 3),
    amountCents: cents,
    currency: 'EUR',
    transactionId: 'T$n',
    counterpartyName: payer,
    remittance: 'Line $n',
  );

  setUp(() async {
    bills = _Bills();
    bank = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 11, 5))..bills = bills;
    statementId = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [line(1, -12000, payer: 'TELECOM NORD'), line(2, -4990, payer: 'Fibre Nord'), line(3, -5000)],
      ),
      sourceSha256: 'f' * 64,
      fileName: 'bills.xml',
    )).statementId;
  });

  Future<StoredBankLine> lineAt(int position) async =>
      (await bank.fetchLines(statementId)).firstWhere((l) => l.position == position);

  BillCandidate billOf(StoredBankLine l, String id) => l.billCandidates.firstWhere((b) => b.obligationId == id);

  group('the domain', () {
    test('a line reads what is left of it, its payments and the bill recorded from it', () {
      final l = StoredBankLine.fromJson({
        'id': 'l1', 'position': 1, 'booking_date': '2026-11-03', 'value_date': '2026-11-03',
        'amount_cents': -12000, 'currency': 'EUR', 'status': 'open', 'remaining_cents': 4000,
        'payments': [
          {'id': 'p1', 'amount_cents': 8000, 'payee': 'Telecom Nord', 'reference': 'TN-80', 'bill_payment': true},
        ],
        'line_bill': {'purchase_id': 'pu1', 'state': 'approved', 'reference': 'F-1', 'obligation_id': 'o1'},
      })!;
      expect(l.leftCents, 4000);
      expect(l.isPartlyMapped, isTrue);
      expect(l.payments.single.billPayment, isTrue);
      expect(l.lineBill?.state, BankLineBillState.approved);
      // A server before #5202 sends none of the new keys: an open line out is all left.
      final old = StoredBankLine.fromJson({
        'id': 'l2', 'position': 2, 'booking_date': '2026-11-03', 'value_date': '2026-11-03',
        'amount_cents': -100, 'currency': 'EUR', 'status': 'open',
      })!;
      expect(old.leftCents, 100);
      expect(old.isPartlyMapped, isFalse);
      expect(old.lineBill, isNull);
    });

    test('a proposal names the one supplier the payee is, folded; none when two are', () {
      final p = BankBillProposal(lineId: 'l', grossCents: 4990, day: DateTime.utc(2026, 11, 3), counterpartyName: 'FIBRE nord');
      expect(p.supplierAmong([(id: 's1', name: 'Fibre Nord'), (id: 's2', name: 'Sud')]), 's1');
      expect(p.supplierAmong([(id: 's1', name: 'Fibre Nord'), (id: 's2', name: 'fibre nord')]), isNull);
      expect(BankBillProposal(lineId: 'l', grossCents: 1, day: DateTime.utc(2026)).supplierAmong([(id: 's', name: '')]),
          isNull, reason: 'a line with no payee names no supplier');
    });
  });

  group('the commands, over the Demo', () {
    test('one debit pays two bills in turn; a third finds nothing left; the undo of one leaves the other', () async {
      final commands = BankImportCommands(bank);
      final out = await lineAt(1);
      expect(await commands.payBill(out, bill: billOf(out, 'bill-80'), requestId: 'p1'), BankLineStatus.open);
      final half = await lineAt(1);
      expect(half.leftCents, 4000);
      expect(half.isPartlyMapped, isTrue);
      expect(await bank.payBill(out.id, bill: billOf(out, 'bill-80'), requestId: 'p1'), BankLineStatus.open,
          reason: 'the same request answers the same');
      expect(await commands.payBill(half, bill: billOf(half, 'bill-40'), requestId: 'p2'), BankLineStatus.reconciled);
      expect(bills.remaining, {'bill-80': 0, 'bill-40': 0});
      final full = await lineAt(1);
      expect(full.payments, hasLength(2));
      expect(full.leftCents, 0);

      await expectLater(bank.unreconcileOut(full.id, reason: 'x', requestId: 'u0'),
          throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkb02)),
          reason: 'two payments: the undo names the one');
      final first = full.payments.first.id;
      expect(await commands.reverseBillPayment(full, reason: 'wrong bill', requestId: 'v1', paymentId: first),
          BankLineStatus.open);
      expect(bills.remaining, {'bill-80': 8000, 'bill-40': 0}, reason: 'the other payment stays');
      expect((await lineAt(1)).leftCents, 8000);
    });

    test('a bill larger than the debit is paid as far as it goes; nothing is paid past it', () async {
      final commands = BankImportCommands(bank);
      final small = await lineAt(3);
      expect(await commands.payBill(small, bill: billOf(small, 'bill-80'), requestId: 'p1'), BankLineStatus.reconciled);
      expect(bills.remaining['bill-80'], 3000);
      expect(await commands.payBill(await lineAt(3), bill: billOf(small, 'bill-40'), requestId: 'p2'), isNull,
          reason: 'nothing left of the movement: nothing is sent');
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
            workspaceMembersProvider.overrideWith((ref) async => const []),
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
      await tester.pumpAndSettle();
    }

    testWidgets('a 120.00 debit pays the 80.00 bill, says 40.00 is left, then pays the 40.00 one', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await lineAt(1)).id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-out-bill-bill-80')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-out-confirm')));
      await tester.pumpAndSettle();
      // The line stays in hand: the same dialog again, saying what is left.
      expect(find.byKey(const ValueKey('bank-out-left')), findsOneWidget);
      expect(find.textContaining('40.00'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('bank-not-invoice')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('bank-ends-book')), findsOneWidget, reason: 'the rest may still be a cost');
      expect(find.byKey(const ValueKey('bank-match-set-aside')), findsNothing, reason: 'a line partly paid is not set aside');
      await tester.tap(find.byKey(const ValueKey('bank-ends-cancel')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await lineAt(1)).id}')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('bank-out-bill-bill-40')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-out-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.reconciled);
      expect(bills.remaining, {'bill-80': 0, 'bill-40': 0});
      expect(find.byKey(const ValueKey('bank-out-left')), findsNothing);
    });

    testWidgets('a debit with nothing to match offers to record the bill only for who captures bills', (tester) async {
      final none = await lineAt(2);
      final answers = <BankOutAnswer?>[];
      Future<void> open({required bool canRecordBill}) async {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => answers.add(
                  await showBankOutReview(
                    context,
                    item: BankWorkItem(none, const [], null),
                    commands: BankImportCommands(bank),
                    page: BankReviewPage(
                      open: const [],
                      readAgain: () async => throw UnsupportedError('nothing is sent here'),
                      onSettled: (_) {},
                    ),
                    canRecordBill: canRecordBill,
                    business: (workspaceId: '', canStartRecurring: canRecordBill, paid: null),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      await open(canRecordBill: false);
      expect(find.byKey(const ValueKey('bank-out-record-bill')), findsNothing);
      expect(find.byKey(const ValueKey('bank-out-recurring')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('bank-out-cancel')));
      await tester.pumpAndSettle();
      await open(canRecordBill: true);
      await tester.tap(find.byKey(const ValueKey('bank-out-recurring')));
      await tester.pump(const Duration(milliseconds: 400)); // the review closes
      expect(answers.last?.next, BankOutNext.recurring);
      await open(canRecordBill: true);
      await tester.tap(find.byKey(const ValueKey('bank-out-record-bill')));
      await tester.pumpAndSettle();
      expect(answers.last?.next, BankOutNext.recordBill);
      final proposal = BankBillProposal.of(none);
      expect(proposal.grossCents, 4990);
      expect(proposal.day, DateTime.utc(2026, 11, 3));
      expect(proposal.description, 'Line 2');
    });
  });
}
