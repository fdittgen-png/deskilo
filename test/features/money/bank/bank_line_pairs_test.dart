// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5285 -- the two lines of a transfer between own accounts close each other,
// on the bank's work list over the Demo's repository (the server's rules:
// pgTAP 863). 2,000.00 leaves the current account on 31 Dec and reaches the
// savings account on 2 Jan: each is proposed to the other, the bank's transfer
// first; paired, both are set aside as a transfer between own accounts and
// name each other, and nothing is booked. A third line of 2,000.00 takes
// neither, two lines of one account are refused, the same request answers the
// same, and reopening either frees both. The proposal is a dialog the person
// confirms or leaves for the other decisions.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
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
  late Map<String, String> statements;

  BankLine line(int n, int cents, DateTime day, {BankLineKind? kind}) => BankLine(
    position: n,
    bookingDate: day,
    valueDate: day,
    amountCents: cents,
    currency: 'EUR',
    transactionId: 'T$n',
    remittance: 'Line $n',
    kind: kind,
  );

  Future<String> import(String account, List<BankLine> lines) async => (await bank.importStatement(
    'ws-1',
    statement: BankStatement(format: BankFileFormat.camt054, account: account, currency: 'EUR', lines: lines),
    sourceSha256: account.padRight(64, '0').substring(0, 64),
    fileName: '$account.xml',
  )).statementId;

  setUp(() async {
    money = DemoMoney();
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2027, 1, 5))
      ..accountNames.addAll({'name:CURRENT': 'Current', 'name:SAVINGS': 'Savings', 'name:RESERVE': 'Reserve'});
    final dec31 = DateTime.utc(2026, 12, 31);
    final jan2 = DateTime.utc(2027, 1, 2);
    statements = {
      'a': await import('CURRENT', [
        line(1, -200000, dec31, kind: BankLineKind.transfer),
        line(2, 200000, dec31),
        line(3, -950, dec31, kind: BankLineKind.fee),
      ]),
      'b': await import('SAVINGS', [
        line(1, 200000, jan2, kind: BankLineKind.transfer),
        line(2, 200000, DateTime.utc(2027, 6, 30), kind: BankLineKind.transfer),
      ]),
      'c': await import('RESERVE', [line(1, 200000, jan2), line(2, -200000, jan2)]),
    };
  });

  Future<StoredBankLine> lineAt(String statement, int position) async =>
      (await bank.fetchLines(statements[statement]!)).firstWhere((l) => l.position == position);

  group('the domain', () {
    test('a line reads the other side of its transfer and the lines that could be', () {
      final paired = StoredBankLine.fromJson({
        'id': 'l1', 'position': 1, 'booking_date': '2026-12-31', 'value_date': '2026-12-31',
        'amount_cents': -200000, 'currency': 'EUR', 'status': 'set_aside',
        'set_aside': {'kind': 'own_transfer', 'note': ''},
        'paired_line': {'id': 'l2', 'statement_id': 's2', 'value_date': '2027-01-02', 'amount_cents': 200000,
                        'account': 'Savings'},
      })!;
      expect(paired.pairedLine?.account, 'Savings');
      expect(paired.pairedLine?.valueDate, DateTime.utc(2027, 1, 2));
      final open = StoredBankLine.fromJson({
        'id': 'l3', 'position': 3, 'booking_date': '2026-12-31', 'value_date': '2026-12-31',
        'amount_cents': -200000, 'currency': 'EUR', 'status': 'open',
        'pair_candidates': [
          {'id': 'l2', 'statement_id': 's2', 'value_date': '2027-01-02', 'amount_cents': 200000, 'account': 'Savings',
           'counterparty_name': 'Me', 'kind': 'transfer'},
        ],
      })!;
      expect(open.pairCandidates.single.kind, BankLineKind.transfer);
      expect(open.pairedLine, isNull);
      final before = StoredBankLine.fromJson({
        'id': 'l4', 'position': 4, 'booking_date': '2026-12-31', 'value_date': '2026-12-31',
        'amount_cents': -200000, 'currency': 'EUR', 'status': 'open',
      })!;
      expect(before.pairCandidates, isEmpty, reason: 'a server before 1217 proposes nothing');
      final other = open.pairCandidates.single;
      expect(bankLinesPair(amountCents: -200000, valueDate: DateTime.utc(2026, 12, 31), other: other, windowDays: 60),
          isTrue);
      expect(bankLinesPair(amountCents: -200000, valueDate: DateTime.utc(2026, 12, 31), other: other, windowDays: 1),
          isFalse, reason: 'two days apart, a window of one');
      expect(bankLinesPair(amountCents: 200000, valueDate: DateTime.utc(2026, 12, 31), other: other, windowDays: 60),
          isFalse, reason: 'two movements in');
    });
  });

  group('the commands, over the Demo', () {
    test('the transfer is proposed first, paired once, books nothing; a third line takes neither', () async {
      final commands = BankImportCommands(bank);
      final debit = await lineAt('a', 1);
      expect(debit.pairCandidates.map((p) => p.account), ['Savings', 'Reserve'],
          reason: 'the bank\'s transfer first; not the same account, not out of the window');
      expect((await lineAt('a', 3)).pairCandidates, isEmpty, reason: 'nothing of 9.50 elsewhere');
      await expectLater(bank.pairLines(debit.id, otherLineId: (await lineAt('a', 2)).id, requestId: 'x1'),
          _refused(DkCode.dkb02));
      await expectLater(bank.pairLines(debit.id, otherLineId: (await lineAt('b', 2)).id, requestId: 'x2'),
          _refused(DkCode.dkb02));
      final credit = await lineAt('b', 1);
      expect(await commands.pair(debit, other: debit.pairCandidates.first, requestId: 'p1'), BankLineStatus.setAside);
      expect((await lineAt('a', 1)).pairedLine?.id, credit.id);
      expect((await lineAt('b', 1)).pairedLine?.id, debit.id);
      expect((await lineAt('b', 1)).setAside?.kind, BankSetAsideKind.ownTransfer);
      expect(money.ledger, isEmpty, reason: 'nothing is booked');
      expect(await bank.pairLines(debit.id, otherLineId: credit.id, requestId: 'p1'), BankLineStatus.setAside,
          reason: 'the same request answers the same');
      await expectLater(bank.pairLines(debit.id, otherLineId: (await lineAt('c', 1)).id, requestId: 'p1'),
          _refused(DkCode.dkg30));
      await expectLater(bank.pairLines((await lineAt('c', 1)).id, otherLineId: debit.id, requestId: 'p2'),
          _refused(DkCode.dkb01));
      await expectLater(bank.pairLines((await lineAt('c', 2)).id, otherLineId: credit.id, requestId: 'p3'),
          _refused(DkCode.dkb01));
      expect((await lineAt('c', 1)).pairCandidates, isEmpty, reason: 'neither is proposed any more');
      expect(await commands.pair(await lineAt('a', 1), other: credit.pairCandidates.first, requestId: 'p4'), isNull,
          reason: 'a line paired already: nothing is sent');
    });

    test('reopening either side frees both; a side set aside alone is paired and keeps its kind', () async {
      final commands = BankImportCommands(bank);
      final debit = await lineAt('a', 1);
      final credit = await lineAt('b', 1);
      await bank.pairLines(debit.id, otherLineId: credit.id, requestId: 'p1');
      expect(await commands.reopen(await lineAt('b', 1), reason: 'not a transfer', requestId: 'o1'), BankLineStatus.open);
      expect((await lineAt('a', 1)).status, BankLineStatus.open, reason: 'the debit is freed too');
      expect((await lineAt('a', 1)).pairedLine, isNull);
      expect((await lineAt('a', 1)).pairCandidates, isNotEmpty);

      await bank.setAside(credit.id, kind: BankSetAsideKind.ownTransfer, note: 'savings', requestId: 's1');
      final alone = await lineAt('b', 1);
      expect(alone.pairCandidates.first.id, debit.id, reason: 'set aside alone, it still waits for its other side');
      expect(await commands.pair(alone, other: alone.pairCandidates.first, requestId: 'p2'), BankLineStatus.setAside);
      expect((await lineAt('b', 1)).setAside?.note, 'savings', reason: 'it keeps what it was set aside with');
    });

    test('money in is paired only by whoever matches', () async {
      bank.mayUnmatch = () => false;
      await expectLater(
        bank.pairLines((await lineAt('a', 1)).id, otherLineId: (await lineAt('b', 1)).id, requestId: 'p1'),
        throwsA(isA<PostgrestException>()),
      );
      expect((await lineAt('a', 1)).status, BankLineStatus.open);
    });
  });

  group('on the work list', () {
    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      final statement = (await bank.fetchStatements('ws-1')).firstWhere((s) => s.id == statements['a']);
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

    Future<void> tapDebit(WidgetTester tester) async {
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await lineAt('a', 1)).id}')));
      await _settle(tester);
    }

    testWidgets('the transfer is proposed, the savings line chosen, and paired once confirmed', (tester) async {
      await pump(tester);
      await tapDebit(tester);
      expect(find.text('A transfer between your own accounts?'), findsOneWidget);
      expect(find.textContaining('Nothing is recorded in the books'), findsOneWidget);
      final credit = await lineAt('b', 1);
      expect(find.byKey(ValueKey('bank-pair-${credit.id}')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('bank-pair-confirm'))).onPressed, isNotNull,
          reason: 'the first proposed line is chosen: confirming needs no pick');
      await tester.tap(find.byKey(const ValueKey('bank-pair-confirm')));
      await _settle(tester);
      expect((await lineAt('a', 1)).pairedLine?.id, credit.id);
      expect((await lineAt('b', 1)).status, BankLineStatus.setAside);
      expect(find.textContaining('Transfer with Savings'), findsOneWidget);
    });

    testWidgets('deciding otherwise leads to the decisions of money out; cancelling sends nothing', (tester) async {
      await pump(tester);
      await tapDebit(tester);
      await tester.tap(find.byKey(const ValueKey('bank-pair-cancel')));
      await _settle(tester);
      expect((await lineAt('a', 1)).status, BankLineStatus.open);
      await tapDebit(tester);
      await tester.tap(find.byKey(const ValueKey('bank-pair-else')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('bank-out-set-aside')), findsOneWidget);
    });

    testWidgets('a pair the other side of which was taken meanwhile is refused, and the line stays open', (tester) async {
      await pump(tester);
      await bank.pairLines((await lineAt('c', 2)).id, otherLineId: (await lineAt('b', 1)).id, requestId: 'elsewhere');
      await tapDebit(tester);
      await tester.tap(find.byKey(ValueKey('bank-pair-${(await lineAt('b', 1)).id}')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('bank-pair-confirm')));
      await _settle(tester);
      expect((await lineAt('a', 1)).status, BankLineStatus.open);
    });
  });

  group('the proposal dialog', () {
    testWidgets('answers the chosen line, nothing to decide otherwise, and null when cancelled', (tester) async {
      final answers = <BankPairChoice?>[];
      final line = StoredBankLine(
        id: 'l1',
        position: 1,
        bookingDate: DateTime.utc(2026, 12, 31),
        valueDate: DateTime.utc(2026, 12, 31),
        amountCents: -200000,
        currency: 'EUR',
        status: BankLineStatus.open,
        pairCandidates: [
          BankPairLine(id: 'b1', statementId: 's2', valueDate: DateTime.utc(2027, 1, 2), amountCents: 200000,
              account: 'Savings'),
          BankPairLine(id: 'c1', statementId: 's3', valueDate: DateTime.utc(2027, 1, 2), amountCents: 200000,
              account: 'Reserve'),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => answers.add(await showBankPairDialog(context, line)),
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
      await tester.tap(find.byKey(const ValueKey('bank-pair-c1')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('bank-pair-confirm')));
      await _settle(tester);
      await answer('bank-pair-else');
      await answer('bank-pair-cancel');
      expect(answers.map((a) => a == null ? 'kept' : a.other?.id ?? 'otherwise'), ['c1', 'otherwise', 'kept']);
    });
  });
}

/// The work list's dialogs open and close by animation: one settle each.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle();
