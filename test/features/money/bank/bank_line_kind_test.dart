// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5205 PR 0 -- a bank line keeps its kind (the server's rules: pgTAP 860). The app sends what the bank's label named
// a movement by its name, the stored line reads it back, a name this build does not know reads as none, the Demo
// keeps it like the server, and the line's row on the work list says it in the words the preview already has.
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show memberNamesProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BankLine line(int n, int cents, {BankLineKind? kind}) => BankLine(
    position: n,
    bookingDate: DateTime.utc(2026, 11, 2),
    valueDate: DateTime.utc(2026, 11, 2),
    amountCents: cents,
    currency: 'EUR',
    transactionId: 'K$n',
    counterpartyName: 'Bank',
    remittance: 'Line $n',
    kind: kind,
  );

  Map<String, Object?> row(Object? kind) => {
    'id': 'l1', 'position': 1, 'booking_date': '2026-11-02', 'value_date': '2026-11-02',
    'amount_cents': -1250, 'currency': 'EUR', 'status': 'open', 'kind': kind,
  };

  group('the wire', () {
    test('the import sends the kind by its name, and no key without one', () {
      expect(line(1, -1250, kind: BankLineKind.fee).toJson()['kind'], 'fee');
      expect(line(2, 4000, kind: BankLineKind.returnedDirectDebit).toJson()['kind'], 'returnedDirectDebit');
      expect(line(3, 4000).toJson().containsKey('kind'), isFalse, reason: 'a server before 1211 is sent what it knew');
    });

    test('the stored line reads its kind; none, null and an unknown name read as none', () {
      expect(StoredBankLine.fromJson(row('fee'))!.kind, BankLineKind.fee);
      expect(StoredBankLine.fromJson(row(null))!.kind, isNull);
      expect(StoredBankLine.fromJson(row('a kind of a later server'))!.kind, isNull);
      expect(StoredBankLine.fromJson(row('fee')..remove('kind'))!.kind, isNull, reason: 'a server before 1211');
      final kept = StoredBankLine.fromJson(row('card'))!.copyWith(status: BankLineStatus.review);
      expect(kept.kind, BankLineKind.card, reason: 'a decision keeps the kind');
    });
  });

  group('over the Demo', () {
    late FakeBankStatementRepository bank;
    late String statementId;

    setUp(() async {
      bank = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 11, 5));
      statementId = (await bank.importStatement(
        'ws-1',
        statement: BankStatement(
          format: BankFileFormat.cfonb120,
          account: 'FR7630006000011234567890189',
          currency: 'EUR',
          lines: [line(1, -1250, kind: BankLineKind.fee), line(2, 20000)],
        ),
        sourceSha256: 'e' * 64,
        fileName: 'kinds.txt',
      )).statementId;
    });

    test('the Demo keeps the kind as the server does', () async {
      final lines = await bank.fetchLines(statementId);
      expect(lines.firstWhere((l) => l.position == 1).kind, BankLineKind.fee);
      expect(lines.firstWhere((l) => l.position == 2).kind, isNull);
    });

    testWidgets('the line\'s row says the kind in the preview\'s words', (tester) async {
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
      await tester.pumpAndSettle();
      expect(find.textContaining('Bank fee · Bank · Line 1'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith('Bank · Line 2')),
        findsOneWidget,
        reason: 'a line without a kind names none',
      );
    });
  });
}
