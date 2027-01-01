// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The movements of a statement on a page over the Demo's repository, for the tests of what is booked from a movement
// without a bill: its booking, its undoing, what an equal one ended as last time, and what waits to be clarified.
import 'package:deskilo/app/realtime_invalidations.dart' show invalidationFor;
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/expense_category_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show currentWorkspaceProvider, memberNamesProvider;
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// The business of the statement: its days read as they do without one.
const _workspace = Workspace(id: 'ws-1', name: 'Space', countryCode: 'US', currencyCode: 'EUR', timezone: 'America/New_York', inviteCode: 'x');

/// The category of the bank's charges.
const bankCharges = ExpenseCategory(id: 'c1', code: 'bank_charges', label: '', sortOrder: 1, builtIn: true, retired: false);

/// Another category in use.
const bankRent = ExpenseCategory(id: 'c2', code: 'rent', label: '', sortOrder: 2, builtIn: true, retired: false);

/// A movement of the statement: its amount, its month of 2026, the account of the other side and what the bank wrote.
typedef BankMovementSeed = ({int cents, int month, String iban, String text});

/// A statement of the Demo's bank and the page that shows its movements.
class BankEntriesPage {
  BankEntriesPage._(this.money, this.bank);

  /// The bank with a statement of [movements], in their order.
  static Future<BankEntriesPage> of(List<BankMovementSeed> movements) async {
    final day = DateTime.utc(2026, 10, 26);
    final money = DemoMoney(events: FakeEventRepository(), clock: () => day);
    final page = BankEntriesPage._(money, FakeBankStatementRepository(money: money, today: day));
    page.bank.entryCategories = () async => page.categories;
    page.statementId = (await page.bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          for (final (i, m) in movements.indexed)
            BankLine(
              position: i + 1,
              bookingDate: DateTime.utc(2026, m.month, 20),
              valueDate: DateTime.utc(2026, m.month, 21),
              amountCents: m.cents,
              currency: 'EUR',
              transactionId: 'T$i',
              counterpartyIban: m.iban,
              remittance: m.text,
            ),
        ],
      ),
      sourceSha256: 'a' * 64,
      fileName: 'entries.xml',
    )).statementId;
    return page;
  }

  final DemoMoney money;
  final FakeBankStatementRepository bank;
  late final String statementId;

  /// The categories of the business as they are now.
  List<ExpenseCategory> categories = const [bankCharges, bankRent];
  var _request = 0;

  /// Adds the open invoice [id] of [cents]; its first letter is its customer.
  void addInvoice(String id, int cents) => money.invoices.add(
    Invoice(
      id: id,
      workspaceId: 'ws-1',
      memberId: id[0],
      number: id,
      issuedAt: DateTime.utc(2026, 10, 2),
      title: id,
      lines: const [],
      totalCents: cents,
      currency: 'EUR',
      memberName: id[0],
      memberAddress: '',
      workspaceName: 'Space',
      workspaceAddress: '',
      issuerName: 'Space',
      signature: '',
    ),
  );

  /// Movement [position], counted from one, as its reader reads it now.
  Future<StoredBankLine> line(int position) async => (await bank.fetchLines(statementId))[position - 1];

  /// Books what is left of movement [position], or [fee] of it.
  Future<void> book(int position, {int? fee, String note = ''}) async {
    final l = await line(position);
    await bank.bookLine(
      l.id,
      note: note,
      requestId: 'seed${_request++}',
      categoryId: fee != null || !l.isMoneyIn ? bankCharges.id : null,
      feeCents: fee,
    );
  }

  /// Shows the movements on a page of [size], with text [scale] times as large and in [locale], to a person of these
  /// rights; [panes] as at the desk. [router] puts the page into a router, [more] overrides what the app knows beside it.
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1200, 1600),
    double scale = 1,
    bool canMatch = true,
    bool canReconcile = true,
    bool canRecordBill = true,
    bool panes = false,
    Locale? locale,
    List<Override> more = const [],
    GoRouter Function(Widget home)? router,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final statement = (await bank.fetchStatements('ws-1')).single;
    final home = Scaffold(
      body: BankLinesView(
        workspaceId: 'ws-1',
        statement: statement,
        canMatch: canMatch,
        canReconcile: canReconcile,
        canRecordBill: canRecordBill,
        panes: panes,
      ),
    );
    Widget scaled(BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // a save reads again what the app's own registry names
          invalidationLookupProvider.overrideWithValue(invalidationFor),
          bankStatementRepositoryProvider.overrideWithValue(bank),
          currentWorkspaceProvider.overrideWith((ref) async => _workspace),
          invoicesProvider.overrideWith((ref) async => [...money.invoices]),
          invoiceMatchesProvider.overrideWith((ref) async => const {}),
          memberNamesProvider.overrideWith((ref) async => const {}),
          expenseCategoriesProvider.overrideWith((ref, _) async => categories),
          vatRatesProvider.overrideWith((ref) async => const []),
          ...more,
        ],
        child: router == null
            ? MaterialApp(
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: scaled,
                home: home,
              )
            : MaterialApp.router(
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: scaled,
                routerConfig: router(home),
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

  /// Opens movement [position] from the list.
  Future<void> open(WidgetTester tester, int position) async {
    final key = 'bank-line-tile-${(await line(position)).id}';
    // With large text a small page builds the first rows alone.
    if (find.byKey(ValueKey(key)).evaluate().isEmpty) {
      final lists = find.byType(Scrollable);
      final beside = find.byKey(const ValueKey('bank-candidates')).evaluate().isNotEmpty;
      await tester.scrollUntilVisible(find.byKey(ValueKey(key)), 60, scrollable: beside ? lists.first : lists.last);
      await tester.pumpAndSettle();
    }
    await press(tester, key);
  }
}
