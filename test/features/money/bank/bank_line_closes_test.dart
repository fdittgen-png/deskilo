// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 checkpoint 4b -- the last two ends of a bank line and their undo, on
// the bank's work list over the Demo's repository (the server's rules: pgTAP
// 857). L6: money in is the arrival of a provider's payout of its amount and
// currency, suggested when one alone is expected within the matching window;
// it names the payout, books nothing, leaves the bank's count, and a payout
// arrives by one line only. L8: any line is set aside with a kind and a note
// ("other" needs one); nothing is recorded. L9: either is reopened with a
// reason, and the payout may then arrive by another line. Refusals, replays
// and the rights of each direction beside every success.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/reconciliation_report.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_line_close_dialogs.dart';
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

void main() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late String statementId;

  BankLine line(int n, int cents, {String payer = ''}) => BankLine(
    position: n,
    bookingDate: DateTime.utc(2026, 10, 20),
    valueDate: DateTime.utc(2026, 10, 21),
    amountCents: cents,
    currency: 'EUR',
    transactionId: 'T$n',
    counterpartyName: payer,
    remittance: 'Line $n',
  );

  PayoutCandidate payout(String id, int cents, {DateTime? arrives}) => PayoutCandidate(
    id: id,
    provider: 'stripe',
    reference: 'po_$id',
    amountCents: cents,
    arrivalDate: arrives ?? DateTime.utc(2026, 10, 20),
  );

  setUp(() async {
    money = DemoMoney();
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 26));
    bank.payouts
      ..add((payout: payout('p1', 98000), currency: 'EUR'))
      ..add((payout: payout('p2', 50000), currency: 'EUR'))
      ..add((payout: payout('p3', 98000), currency: 'USD'));
    statementId = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          line(1, 98000, payer: 'Stripe Payments Europe'),
          line(2, 98000),
          line(3, -1250, payer: 'Bank'),
          line(4, 4000),
        ],
      ),
      sourceSha256: 'f' * 64,
      fileName: 'closes.xml',
    )).statementId;
  });

  Future<StoredBankLine> lineAt(int position) async =>
      (await bank.fetchLines(statementId)).firstWhere((l) => l.position == position);

  group('the domain', () {
    test('a payout is suggested only when it alone is expected within the window', () {
      final day = DateTime.utc(2026, 10, 21);
      final near = payout('a', 100, arrives: DateTime.utc(2026, 10, 19));
      final far = payout('b', 100, arrives: DateTime.utc(2026, 8, 2));
      expect(suggestedPayout([near, far], valueDate: day, windowDays: 60)?.id, 'a');
      expect(suggestedPayout([near, far], valueDate: day, windowDays: 1), isNull, reason: 'none within one day');
      expect(suggestedPayout([near, payout('c', 100, arrives: day)], valueDate: day, windowDays: 60), isNull,
          reason: 'two fit: the person picks');
      expect(
        suggestedPayout([const PayoutCandidate(id: 'd', provider: 'mollie', reference: 'x', amountCents: 100)],
            valueDate: day, windowDays: 60),
        isNull,
        reason: 'a payout with no expected day is offered, never suggested',
      );
    });

    test('a line reads its payout, its candidates and what it was set aside as; neither is open', () {
      final l = StoredBankLine.fromJson({
        'id': 'l1', 'position': 1, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': 98000, 'currency': 'EUR', 'status': 'payout',
        'payout': {'id': 'p1', 'provider': 'stripe', 'reference': 'po_1', 'amount_cents': 98000, 'arrival_date': '2026-10-20'},
      })!;
      expect(l.status, BankLineStatus.payout);
      expect(l.payout?.reference, 'po_1');
      final aside = StoredBankLine.fromJson({
        'id': 'l2', 'position': 2, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': -1250, 'currency': 'EUR', 'status': 'set_aside',
        'set_aside': {'kind': 'own_transfer', 'note': 'to savings'},
      })!;
      expect(aside.status, BankLineStatus.setAside);
      expect(aside.setAside?.kind, BankSetAsideKind.ownTransfer);
      expect(aside.setAside?.note, 'to savings');
      expect(BankSetAsideKind.fromWire('a kind of a later server'), BankSetAsideKind.other);
      expect(BankLineStatus.fromWire('setAside'), isNull, reason: 'the wire name is set_aside');
      expect(BankLineStatus.payout.isOpen || BankLineStatus.setAside.isOpen, isFalse);
      final open = StoredBankLine.fromJson({
        'id': 'l3', 'position': 3, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': 98000, 'currency': 'EUR', 'status': 'open',
        'payout_candidates': [
          {'id': 'p1', 'provider': 'stripe', 'reference': 'po_1', 'amount_cents': 98000, 'arrival_date': null},
        ],
      })!;
      expect(open.payoutCandidates.single.arrivalDate, isNull);
      expect(open.setAside, isNull);
      // The report lists the arrival of a payout as matched, and what was set aside by itself.
      expect(BankReportSection.of(l), BankReportSection.matched);
      expect(BankReportSection.of(aside), BankReportSection.setAside);
    });
  });

  group('the commands, over the Demo', () {
    test('L6: a payout arrives by one line, once; it books nothing and leaves the count; reopened, by another', () async {
      final commands = BankImportCommands(bank);
      final first = await lineAt(1);
      expect(first.payoutCandidates.map((p) => p.id), ['p1'], reason: 'of its amount and currency only');
      expect((await lineAt(4)).payoutCandidates, isEmpty);
      expect(await commands.linkPayout(first, payout: payout('p2', 50000), requestId: 'x0'), isNull,
          reason: 'another amount: nothing is sent');
      await expectLater(bank.linkPayout(first.id, payoutId: 'p3', requestId: 'x1'), _refused(DkCode.dkb02));
      expect(await commands.linkPayout(first, payout: first.payoutCandidates.single, requestId: 'r1'), BankLineStatus.payout);
      expect(await bank.linkPayout(first.id, payoutId: 'p1', requestId: 'r1'), BankLineStatus.payout,
          reason: 'the same request answers the same');
      await expectLater(bank.linkPayout((await lineAt(2)).id, payoutId: 'p1', requestId: 'r1'), _refused(DkCode.dkg30));
      expect((await lineAt(1)).payout?.reference, 'po_p1');
      expect(money.ledger, isEmpty, reason: 'nothing is booked');
      expect((await lineAt(2)).payoutCandidates, isEmpty, reason: 'the payout arrived by line 1');
      await expectLater(bank.linkPayout((await lineAt(2)).id, payoutId: 'p1', requestId: 'r2'), _refused(DkCode.dkb01));
      expect((await bank.fetchStatements('ws-1')).single.openCount, 3, reason: 'the payout\'s arrival is no longer open');

      expect(await commands.reopen(await lineAt(1), reason: ' ', requestId: 'o0'), isNull, reason: 'no reason, nothing sent');
      expect(await commands.reopen(await lineAt(1), reason: 'another payout', requestId: 'o1'), BankLineStatus.open);
      expect(bank.reopenings['o1']?.reason, 'another payout');
      expect((await lineAt(1)).payout, isNull);
      final second = await lineAt(2);
      expect(await commands.linkPayout(second, payout: second.payoutCandidates.single, requestId: 'r3'), BankLineStatus.payout,
          reason: 'reopened, the payout may arrive by another line');
    });

    test('L8: set aside with a kind; "other" needs a note; reopened with a reason; a closed line is not reopened twice',
        () async {
      final commands = BankImportCommands(bank);
      expect(await commands.setAside(await lineAt(3), kind: BankSetAsideKind.other, note: ' ', requestId: 's0'), isNull,
          reason: '"other" without a note: nothing is sent');
      await expectLater(bank.setAside((await lineAt(3)).id, kind: BankSetAsideKind.other, note: '', requestId: 's0'),
          _refused(DkCode.dkb02));
      expect(await commands.setAside(await lineAt(3), kind: BankSetAsideKind.bankFee, note: 'October', requestId: 's1'),
          BankLineStatus.setAside);
      expect((await lineAt(3)).setAside?.note, 'October');
      await expectLater(bank.setAside((await lineAt(3)).id, kind: BankSetAsideKind.tax, note: '', requestId: 's2'),
          _refused(DkCode.dkb01));
      expect(money.ledger, isEmpty, reason: 'no expense is recorded');
      expect(await commands.reopen(await lineAt(3), reason: 'it is a supplier\'s bill', requestId: 'o1'), BankLineStatus.open);
      await expectLater(bank.reopen((await lineAt(3)).id, reason: 'again', requestId: 'o2'), _refused(DkCode.dkb01));
    });

    test('money in is set aside or arrives only by whoever matches', () async {
      bank.mayUnmatch = () => false;
      await expectLater(bank.setAside((await lineAt(4)).id, kind: BankSetAsideKind.private, note: '', requestId: 's1'),
          throwsA(isA<PostgrestException>()));
      await expectLater(bank.linkPayout((await lineAt(1)).id, payoutId: 'p1', requestId: 'r1'),
          throwsA(isA<PostgrestException>()));
      expect(await bank.setAside((await lineAt(3)).id, kind: BankSetAsideKind.bankFee, note: '', requestId: 's2'),
          BankLineStatus.setAside, reason: 'money out is the payer\'s');
    });
  });

  group('on the work list', () {
    Future<void> pump(WidgetTester tester, {bool canMatch = true, bool canReconcile = true}) async {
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
              body: BankLinesView(
                workspaceId: 'ws-1',
                statement: statement,
                canMatch: canMatch,
                canReconcile: canReconcile,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder tile(String id) => find.byKey(ValueKey('bank-line-tile-$id'));

    Future<void> tapLine(WidgetTester tester, int position) async {
      await tester.tap(tile((await lineAt(position)).id));
      await tester.pumpAndSettle();
    }

    testWidgets('money in is the suggested payout\'s arrival, then is reopened', (tester) async {
      await pump(tester);
      await tapLine(tester, 1);
      await tester.tap(find.byKey(const ValueKey('bank-not-invoice')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('bank-match-as-payout')));
      await tester.pumpAndSettle();
      expect(find.textContaining('nothing is recorded here'), findsOneWidget);
      expect(find.textContaining('suggested: same amount, expected within 60 days'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bank-payout-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.payout);
      expect(find.textContaining('Stripe payout po_p1 arrived'), findsOneWidget);

      await tapLine(tester, 1);
      expect(find.text('Reopen this movement?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.payout, reason: 'nothing is sent without a reason');
      await tester.enterText(find.byKey(const ValueKey('bank-undo-reason')), 'another payout');
      await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.open);
    });

    testWidgets('money out is set aside as private; "other" asks for a note', (tester) async {
      await pump(tester);
      await tapLine(tester, 3);
      await tester.tap(find.byKey(const ValueKey('bank-not-invoice')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('bank-match-set-aside')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Nothing is recorded: no expense'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bank-set-aside-kind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Other').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-set-aside-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Say what this movement is.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bank-set-aside-kind')));
      await tester.pumpAndSettle();
      expect(find.text('Bank fee'), findsNothing, reason: 'a charge of the bank is a cost');
      await tester.tap(find.text('Private').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-set-aside-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(3)).setAside?.kind, BankSetAsideKind.private);
      expect(find.textContaining('Set aside: Private'), findsOneWidget);
    });

    testWidgets('a movement put to clarify stays in the list with its note', (tester) async {
      await pump(tester);
      await tapLine(tester, 3);
      await tester.tap(find.byKey(const ValueKey('bank-not-invoice')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('bank-match-set-aside')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byKey(const ValueKey('bank-set-aside-note')), 'whose card?');
      await tester.tap(find.byKey(const ValueKey('bank-set-aside-confirm')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect((await lineAt(3)).isToDo, isTrue);
      expect(find.textContaining('To clarify: whose card?'), findsOneWidget);
    });

    testWidgets('a movement booked as a cost says its category, never an invoice', (tester) async {
      const charges = ExpenseCategory(
        id: 'c1', code: 'bank_charges', label: '', sortOrder: 1, builtIn: true, retired: false);
      bank.seedCost((await lineAt(3)).id, charges);
      await pump(tester);
      expect(find.textContaining('Booked as Bank charges'), findsOneWidget);
    });

    testWidgets('a line set aside is reopened only by the right of its direction', (tester) async {
      await bank.setAside((await lineAt(3)).id, kind: BankSetAsideKind.bankFee, note: '', requestId: 's1');
      await bank.setAside((await lineAt(4)).id, kind: BankSetAsideKind.private, note: '', requestId: 's2');
      await pump(tester, canReconcile: false);
      expect(tester.widget<ListTile>(tile((await lineAt(3)).id)).onTap, isNull, reason: 'money out is the payer\'s');
      expect(tester.widget<ListTile>(tile((await lineAt(4)).id)).onTap, isNotNull, reason: 'money in is the biller\'s');
    });

    testWidgets('a payout that arrived by another line meanwhile is refused, and the line stays open', (tester) async {
      await pump(tester);
      await bank.linkPayout((await lineAt(2)).id, payoutId: 'p1', requestId: 'elsewhere');
      await tapLine(tester, 1);
      await tester.tap(find.byKey(const ValueKey('bank-not-invoice')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('bank-match-as-payout')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-payout-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.open);
    });
  });

  group('the dialogs of the two ends', () {
    Future<void> host(WidgetTester tester, Future<Object?> Function(BuildContext) open, List<Object?> answers) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => answers.add(await open(context)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('the payout dialog suggests none of two and answers nothing when cancelled', (tester) async {
      final answers = <Object?>[];
      final line = StoredBankLine(
        id: 'l1',
        position: 1,
        bookingDate: DateTime.utc(2026, 10, 21),
        valueDate: DateTime.utc(2026, 10, 21),
        amountCents: 98000,
        currency: 'EUR',
        status: BankLineStatus.open,
        payoutCandidates: [payout('a', 98000), payout('b', 98000)],
      );
      await host(tester, (context) => showBankPayoutDialog(context, line), answers);
      expect(find.textContaining('suggested'), findsNothing, reason: 'two fit: the person picks');
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('bank-payout-confirm'))).onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('bank-payout-cancel')));
      await tester.pumpAndSettle();
      expect(answers, [null]);
    });

    testWidgets('the set-aside dialog answers its kind and note', (tester) async {
      final answers = <Object?>[];
      await host(tester, showBankSetAsideDialog, answers);
      await tester.enterText(find.byKey(const ValueKey('bank-set-aside-note')), ' October fee ');
      await tester.tap(find.byKey(const ValueKey('bank-set-aside-confirm')));
      await tester.pumpAndSettle();
      expect(answers, [(kind: BankSetAsideKind.toClarify, note: 'October fee')]);
    });
  });
}
