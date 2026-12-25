// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of one statement whose one movement, 245.00 of a card terminal, holds the money of several customers.
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/expense_category_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The business whose bank it is.
const _workspace = Workspace(id: 'ws-1', name: 'Space', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'x');

/// An open invoice of [total] cents of [customer], issued on [day] of October.
Invoice spreadInvoice(String number, int total, String customer, {int day = 20}) => Invoice(
  id: 'id-$number',
  workspaceId: 'ws-1',
  memberId: 'm-$customer',
  number: number,
  issuedAt: DateTime.utc(2026, 10, day),
  title: number,
  lines: const [],
  totalCents: total,
  currency: 'EUR',
  memberName: customer,
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

/// The widget with the key [k].
Finder spreadKey(String k) => find.byKey(ValueKey(k));

/// The page of the statement, the bank of the Demo behind it, and what a person does there.
class SpreadBank {
  SpreadBank(this.tester, {this.makeBank = _plainBank});

  final WidgetTester tester;

  /// Makes the bank of the Demo the page works on: a test gives one whose answers get lost.
  final FakeBankStatementRepository Function(DemoMoney money, DateTime today) makeBank;

  static FakeBankStatementRepository _plainBank(DemoMoney money, DateTime today) =>
      FakeBankStatementRepository(money: money, today: today);

  late final FakeBankStatementRepository bank;
  late final String _statementId;

  /// Shows the page over [invoices] on a screen of [size]: at the desk with both [panes], [filmed] as a recording
  /// shows it, with text [scale] times as large, in [locale]. [before] acts on the movement before the page reads it;
  /// the business files its costs under [categories].
  Future<void> open(
    List<Invoice> invoices, {
    Size size = const Size(1200, 2400),
    bool panes = false,
    bool filmed = false,
    double scale = 1,
    Locale? locale,
    List<ExpenseCategory> categories = const [],
    Future<void> Function(FakeBankStatementRepository bank, String lineId)? before,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final money = DemoMoney()..invoices.addAll(invoices);
    bank = makeBank(money, DateTime.utc(2026, 10, 26))..entryCategories = (() async => categories);
    final result = await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          BankLine(
            position: 1,
            bookingDate: DateTime.utc(2026, 10, 20),
            valueDate: DateTime.utc(2026, 10, 20),
            amountCents: 24500,
            currency: 'EUR',
            transactionId: 'T1',
            counterpartyName: 'Card terminal',
            remittance: 'Payout 4711',
          ),
        ],
      ),
      sourceSha256: 'c' * 64,
      fileName: 'm.xml',
    );
    _statementId = result.statementId;
    final statement = (await bank.fetchStatements('ws-1')).singleWhere((s) => s.id == _statementId);
    if (before != null) await before(bank, (await line()).id);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankStatementRepositoryProvider.overrideWithValue(bank),
          currentWorkspaceProvider.overrideWith((ref) async => _workspace),
          expenseCategoriesProvider.overrideWith((ref, _) async => categories),
          if (filmed) recordingPrivacyProvider.overrideWithValue(true),
          invoicesProvider.overrideWith((ref) async => [...invoices]),
          invoiceMatchesProvider.overrideWith((ref) async => {...money.invoiceMatchesStore}),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, page) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: page!,
          ),
          home: Scaffold(
            body: BankLinesView(workspaceId: 'ws-1', statement: statement, canMatch: true, canReconcile: false, panes: panes),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The movement as the bank of the Demo answers it now.
  Future<StoredBankLine> line() async => (await bank.fetchLines(_statementId)).single;

  /// How many movements the statement counts as to do.
  Future<int> toDo() async =>
      (await bank.fetchStatements('ws-1')).singleWhere((s) => s.id == _statementId).openCount;

  /// Presses the widget with the key [k].
  Future<void> press(String k) async {
    if (spreadKey(k).evaluate().isEmpty) {
      // Under what the statement says about itself, a movement is built once it is scrolled to.
      await tester.scrollUntilVisible(spreadKey(k), 200, scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(spreadKey(k));
    await tester.pump();
    await tester.tap(spreadKey(k));
    await tester.pumpAndSettle();
  }

  /// Opens the movement from the list.
  Future<void> openLine() async => press('bank-line-tile-${(await line()).id}');
}
