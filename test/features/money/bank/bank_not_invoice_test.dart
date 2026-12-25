// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A movement that is no invoice, ended on the bank page (showBankLineEnds) over the Demo's repository: a charge of the bank booked with two
// presses, interest received, the note that goes along to another end, and a cost a second person must approve.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/expense_category_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show memberNamesProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The category of the bank's charges, and another one in use.
const _charges = ExpenseCategory(id: 'c1', code: 'bank_charges', label: '', sortOrder: 1, builtIn: true, retired: false);
const _rent = ExpenseCategory(id: 'c2', code: 'rent', label: '', sortOrder: 2, builtIn: true, retired: false);

void main() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late String statementId;
  var categories = const [_charges, _rent];

  // 1: a charge of the bank, 2: interest received.
  setUp(() async {
    categories = const [_charges, _rent];
    money = DemoMoney(clock: () => DateTime.utc(2026, 10, 26));
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 26))
      ..entryCategories = (() async => categories);
    statementId = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          for (final (i, cents) in const [-1890, 320].indexed)
            BankLine(
              position: i + 1,
              bookingDate: DateTime.utc(2026, 10, 20),
              valueDate: DateTime.utc(2026, 10, 21),
              amountCents: cents,
              currency: 'EUR',
              transactionId: 'T$i',
              remittance: i == 0 ? 'Account charge' : 'Interest',
            ),
        ],
      ),
      sourceSha256: 'a' * 64,
      fileName: 'ends.xml',
    )).statementId;
  });

  /// Movement [position] as its reader reads it now.
  Future<StoredBankLine> line(int position) async => (await bank.fetchLines(statementId))[position - 1];

  /// The movements of the statement on a page of [size], with text [scale] times as large.
  Future<void> pump(WidgetTester tester, {Size size = const Size(1200, 1600), double scale = 1, bool mayRecordBill = true}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final statement = (await bank.fetchStatements('ws-1')).single;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankStatementRepositoryProvider.overrideWithValue(bank),
          invoicesProvider.overrideWith((ref) async => const []),
          invoiceMatchesProvider.overrideWith((ref) async => const {}),
          memberNamesProvider.overrideWith((ref) async => const {}),
          expenseCategoriesProvider.overrideWith((ref, _) async => categories),
          vatRatesProvider.overrideWith((ref) async => const []),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: BankLinesView(
              workspaceId: 'ws-1',
              statement: statement,
              canMatch: true,
              canReconcile: true,
              canRecordBill: mayRecordBill,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Presses the control [key], scrolled into sight.
  Future<void> press(WidgetTester tester, String key) async {
    final control = find.byKey(ValueKey(key));
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  /// Opens movement [position].
  Future<void> open(WidgetTester tester, int position) async {
    final key = 'bank-line-tile-${(await line(position)).id}';
    // With large text a small page builds the first rows alone.
    if (find.byKey(ValueKey(key)).evaluate().isEmpty) {
      await tester.scrollUntilVisible(find.byKey(ValueKey(key)), 60, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
    }
    await press(tester, key);
  }

  testWidgets('a charge of the bank is booked with two presses after its movement was opened', (tester) async {
    await pump(tester);
    await open(tester, 1);
    await press(tester, 'bank-not-invoice');
    expect(find.text('Book €18.90 as Bank charges'), findsOneWidget);
    await press(tester, 'bank-ends-book');
    final booked = (await line(1)).booked.entries.single;
    expect((booked.kind, booked.amountCents, booked.categoryId, booked.vatPercent), (BankEntryKind.cost, 1890, 'c1', null));
    expect((await line(1)).status, BankLineStatus.reconciled);
    expect(find.textContaining('Booked as Bank charges'), findsWidgets);
  });

  testWidgets('interest received is booked with its note, and an income with VAT is sent to the invoices', (tester) async {
    await pump(tester);
    await open(tester, 2);
    await press(tester, 'bank-not-invoice');
    expect(find.textContaining('needs an invoice'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-ends-invoices')), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-ends-category')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('bank-ends-note')), 'third quarter');
    await press(tester, 'bank-ends-book');
    final booked = (await line(2)).booked.entries.single;
    expect((booked.kind, booked.amountCents, booked.note), (BankEntryKind.income, 320, 'third quarter'));
  });

  testWidgets('the note goes along to the movement set aside, and back', (tester) async {
    await pump(tester);
    await open(tester, 2);
    await press(tester, 'bank-not-invoice');
    await tester.enterText(find.byKey(const ValueKey('bank-ends-note')), 'whose is it?');
    await press(tester, 'bank-match-set-aside');
    await tester.enterText(find.byKey(const ValueKey('bank-set-aside-note')), 'whose is this?');
    await press(tester, 'bank-set-aside-cancel');
    expect(find.text('whose is this?'), findsOneWidget);
    await press(tester, 'bank-match-set-aside');
    await press(tester, 'bank-set-aside-confirm');
    expect((await line(2)).booked.toClarify?.note, 'whose is this?');
    expect(find.textContaining('To clarify: whose is this?'), findsOneWidget);
  });

  testWidgets('without the category of the bank nothing is preset, and the person chooses', (tester) async {
    categories = [_charges.copyWith(retired: true), _rent];
    await pump(tester);
    await open(tester, 1);
    await press(tester, 'bank-not-invoice');
    final button = find.byKey(const ValueKey('bank-ends-book'));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await press(tester, 'bank-ends-category');
    await tester.tap(find.text('Rent').last);
    await tester.pumpAndSettle();
    await press(tester, 'bank-ends-book');
    expect((await line(1)).booked.entries.single.categoryId, 'c2');
  });

  testWidgets('a cost a second person must approve goes on to a bill, and nothing is booked', (tester) async {
    bank.requireCostAlone = (cents) async => throw const PostgrestException(message: 'second', code: DkCode.dkx11);
    await pump(tester);
    await open(tester, 1);
    await press(tester, 'bank-not-invoice');
    await press(tester, 'bank-ends-book');
    expect(find.byKey(const ValueKey('bank-ends-second-person')), findsOneWidget);
    expect(money.bankEntries, isEmpty);
    expect(find.byKey(const ValueKey('bank-ends-book')), findsNothing);
    await press(tester, 'bank-ends-record-bill');
    expect(find.byKey(const ValueKey('purchase-invoice-date')), findsOneWidget, reason: 'the form of the bill');
    expect(find.byKey(const ValueKey('bank-ends')), findsNothing);
  });

  testWidgets('a cost that was not saved keeps what was typed and is booked once by the next try', (tester) async {
    bank.booksClosedThrough = DateTime.utc(2026, 10, 31);
    await pump(tester);
    await open(tester, 1);
    await press(tester, 'bank-not-invoice');
    await tester.enterText(find.byKey(const ValueKey('bank-ends-note')), 'October');
    await press(tester, 'bank-ends-book');
    expect(find.byKey(const ValueKey('bank-review-problem')), findsOneWidget);
    bank.booksClosedThrough = null;
    await press(tester, 'bank-ends-book');
    expect((await line(1)).booked.entries.single.note, 'October');
    expect(money.bankEntries, hasLength(1));
  });

  for (final position in [1, 2]) {
    testWidgets('the ends of movement $position stand on a phone with text twice as large', (tester) async {
      await pump(tester, size: const Size(390, 844), scale: 2);
      await open(tester, position);
      await press(tester, 'bank-not-invoice');
      await tester.ensureVisible(find.byKey(const ValueKey('bank-match-set-aside')));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byKey(const ValueKey('bank-ends-book'))).height, greaterThanOrEqualTo(48));
    });
  }
}
