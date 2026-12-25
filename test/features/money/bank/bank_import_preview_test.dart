// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- a French bank's OFX (synthetic, the structure of a real export) through the import as the person uses it:
// the preview names the account it lands on by its IBAN, the period, the derived opening balance and each movement
// with its kind and what it may settle; Import writes it; the same file again shows every movement already imported
// and adds nothing. A file of an account the business does not know offers to add it in the same sheet, never a dead
// end. At desk width and on a phone.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart' show BankAccount;
import 'package:deskilo/features/money/presentation/widgets/bank_statements_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';


final _ofx = File('test/features/money/fixtures/bank/ofx_french_1252.ofx').readAsBytesSync();

const _iban = 'FR7699999000011234567890152';
const _known = BankAccount(id: 'acct-fr', name: 'Compte courant', iban: _iban, currency: 'EUR');
const _other = BankAccount(id: 'acct-ch', name: 'Postfinance', iban: 'CH9300762011623852957', currency: 'CHF');

/// The invoice the Lumi transfer's label names, still open.
final _lumi = Invoice(
  id: 'inv-42',
  workspaceId: 'ws-1',
  memberId: 'm-lumi',
  number: 'F-2026-0042',
  issuedAt: DateTime.utc(2026, 3, 31),
  title: 'F-2026-0042',
  lines: const <InvoiceLine>[],
  totalCents: 25000,
  currency: 'EUR',
  memberName: 'Atelier Lumi',
  memberAddress: '',
  workspaceName: 'Demo',
  workspaceAddress: '',
  issuerName: 'Demo',
  signature: '',
);

void main() {
  late FakeBankStatementRepository bank;
  late FakeBankAccountRepository accounts;
  late List<int> picked;

  Future<void> pump(WidgetTester tester, {required List<BankAccount> known, Size size = const Size(1200, 3000)}) async {
    final money = DemoMoney();
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 5, 2));
    accounts = FakeBankAccountRepository(bank, accounts: known);
    picked = _ofx;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          filePickerProvider.overrideWithValue((_) async => XFile.fromData(Uint8List.fromList(picked), name: 'releve.ofx')),
          bankStatementRepositoryProvider.overrideWithValue(bank),
          bankAccountRepositoryProvider.overrideWithValue(accounts),
          invoicesProvider.overrideWith((ref) async => [_lumi]),
          invoiceMatchesProvider.overrideWith((ref) async => {}),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: BankStatementsView(workspaceId: 'ws-1', currency: 'EUR', canMatch: true, canReconcile: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> chooseFile(WidgetTester tester) async {
    final pick = find.byKey(const ValueKey('bank-import'));
    await tester.ensureVisible(pick);
    await tester.tap(pick);
    await tester.pumpAndSettle();
  }

  Future<void> importIt(WidgetTester tester) async {
    final button = find.byKey(const ValueKey('bank-preview-import'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('the preview lands on the account by its IBAN, says what each movement is and may settle; the same '
      'file again adds nothing', (tester) async {
    await pump(tester, known: const [_known, _other]);
    await chooseFile(tester);

    expect(find.text('Import a bank statement'), findsOneWidget);
    expect(find.textContaining('Compte courant · $_iban'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-preview-unknown')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('bank-preview-opening'))).data,
      contains('worked out from the closing balance'),
    );
    expect(find.textContaining('MARIE DUPRÉ LOYER AVR'), findsOneWidget, reason: 'the accented label is read');
    expect(find.textContaining('Instant transfer'), findsNWidgets(2));
    expect(find.textContaining('Returned direct debit'), findsOneWidget);
    expect(find.textContaining('Proposed: invoice F-2026-0042, Atelier Lumi'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('bank-check')), matching: find.text('The first statement of this account')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('bank-check-explained')), findsNothing, reason: 'nothing is matched before the import');
    expect(find.text('Import 9 movements'), findsOneWidget);

    await importIt(tester);
    expect(find.textContaining('Imported: 9 new entries'), findsOneWidget);
    final statements = await bank.fetchStatements('ws-1');
    expect(statements, hasLength(1));
    expect(statements.single.account, _iban);
    expect(await bank.fetchLines(statements.single.id), hasLength(9), reason: 'the lines are where reconciliation is');

    await chooseFile(tester);
    expect(find.textContaining('Already imported'), findsNWidgets(9));
    expect(find.text('Import (nothing new)'), findsOneWidget);
    await importIt(tester);
    expect(await bank.fetchStatements('ws-1'), hasLength(1), reason: 'the same file adds nothing');
  });

  testWidgets('a file of an account the business does not know offers to add it, and lands there', (tester) async {
    await pump(tester, known: const [_other]);
    await chooseFile(tester);

    expect(find.byKey(const ValueKey('bank-preview-unknown')), findsOneWidget);
    expect(find.textContaining('Add $_iban as a new account'), findsOneWidget);
    await importIt(tester);

    final saved = await accounts.accounts('ws-1');
    expect(saved.where((a) => a.iban == _iban), hasLength(1), reason: 'the account is added with the file\'s IBAN');
    expect((await bank.fetchStatements('ws-1')).single.account, _iban);
  });

  testWidgets('on a phone the preview and the import work the same', (tester) async {
    await pump(tester, known: const [_known], size: const Size(390, 844));
    await chooseFile(tester);
    expect(find.text('Import a bank statement'), findsOneWidget);
    await importIt(tester);
    expect(await bank.fetchStatements('ws-1'), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets("the bank's own text stands on its movement, once", (tester) async {
    await pump(tester, known: const [_known], size: const Size(390, 3000));
    const label = '<NAME>VIR INST ATELIER LUMI F-2026-004';
    picked = String.fromCharCodes(_ofx).replaceFirst(label, '$label\n<MEMO>Loyer avril, merci').codeUnits;
    await chooseFile(tester);
    final movement = find.ancestor(of: find.text('Loyer avril, merci'), matching: find.byType(ListTile));
    expect(movement, findsOneWidget);
    expect(find.descendant(of: movement, matching: find.textContaining('ATELIER LUMI')), findsOneWidget);
    expect(find.textContaining('CHANTAL ROUX'), findsOneWidget, reason: 'a label that only adds the kind is not repeated');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a QIF is of the account the business picks: previewed and imported there', (tester) async {
    await pump(tester, known: const [_known]);
    picked = File('test/features/money/fixtures/bank/qif_statement.qif').readAsBytesSync();
    await chooseFile(tester);
    expect(find.text('Import a bank statement'), findsOneWidget);
    expect(find.textContaining('Quicken (QIF)'), findsOneWidget);
    expect(find.textContaining('Compte courant · $_iban'), findsOneWidget, reason: 'the only account, picked');
    expect(find.text('Import 3 movements'), findsOneWidget);
    await importIt(tester);
    final statements = await bank.fetchStatements('ws-1');
    expect(statements.single.account, _iban);
    expect(await bank.fetchLines(statements.single.id), hasLength(3));
  });

  testWidgets('a file that is not a statement is refused in words and nothing is imported', (tester) async {
    await pump(tester, known: const [_known]);
    final broken = String.fromCharCodes(_ofx).replaceFirst('<STMTRS>', '<NOPE>').replaceFirst('</STMTRS>', '</NOPE>');
    picked = broken.codeUnits;
    await chooseFile(tester);
    expect(find.text('Import a bank statement'), findsNothing);
    expect(find.textContaining('Nothing was imported'), findsOneWidget);
    expect(await bank.fetchStatements('ws-1'), isEmpty);
  });
}
