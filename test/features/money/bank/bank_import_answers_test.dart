// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant (#5136): an import of a bank file always answers where the person
// is looking. Opened through the real door (`showBankStatementsSheet`, a modal
// sheet over a page), a refused file, a file that cannot be opened, a missing
// bank account and the confirmation of an import are said in a place nothing
// covers; a save that fails ends its wait with a sentence and can be sent
// again; a statement whose file could not be kept says that it is imported.
//
// Every assertion on a sentence is `.hitTestable()`: a notice drawn on the
// page under the sheet is found by `find.text` and seen by nobody.
//
// The two answers a person waits for are held on every platform the app
// ships to: the desktops at a desk's width, the phones at a phone's. The file
// needs nothing of the device (no `dart:io`), so it also runs in a browser:
// `flutter test --platform chrome <this file>`.
//
// The files are made up here. No real statement is a fixture.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_statements_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

String _movement(String id, String day, String amount, String name) =>
    '<STMTTRN>\n<TRNTYPE>OTHER\n<DTPOSTED>$day\n<TRNAMT>$amount\n<FITID>$id\n<NAME>$name\n</STMTTRN>\n';

String _statement({String account = '12345678901'}) =>
    '<STMTTRNRS>\n<TRNUID>1\n<STATUS>\n<CODE>0\n<SEVERITY>INFO\n</STATUS>\n<STMTRS>\n<CURDEF>EUR\n'
    '<BANKACCTFROM>\n<BANKID>99999\n<BRANCHID>00001\n<ACCTID>$account\n<ACCTTYPE>CHECKING\n</BANKACCTFROM>\n'
    '<BANKTRANLIST>\n<DTSTART>20261101\n<DTEND>20261130\n'
    '${_movement('A1', '20261103', '-45.90', 'PRLV SEPA ENERGIE PLUS')}'
    '${_movement('A2', '20261105', '1200.00', 'VIR INST RENÉE LEFÈVRE LOYER')}'
    '${_movement('A3', '20261112', '250.00', 'VIR SEPA ATELIER CÔTÉ F-2026-0042')}'
    '</BANKTRANLIST>\n<LEDGERBAL>\n<BALAMT>1404.10\n<DTASOF>20261130\n</LEDGERBAL>\n</STMTRS>\n</STMTTRNRS>\n';

/// An OFX 1 file as a French bank writes it: SGML, Windows-1252.
List<int> _ofx(String statements) => latin1.encode(
  'OFXHEADER:100\nDATA:OFXSGML\nVERSION:102\nSECURITY:NONE\nENCODING:USASCII\nCHARSET:1252\nCOMPRESSION:NONE\n'
  'OLDFILEUID:NONE\nNEWFILEUID:NONE\n\n<OFX>\n<SIGNONMSGSRSV1>\n<SONRS>\n<STATUS>\n<CODE>0\n<SEVERITY>INFO\n</STATUS>\n'
  '<DTSERVER>20261201120000\n<LANGUAGE>FRA\n</SONRS>\n</SIGNONMSGSRSV1>\n<BANKMSGSRSV1>\n$statements</BANKMSGSRSV1>\n</OFX>\n',
);

final _good = _ofx(_statement());

/// Two accounts in one file: the reader refuses it whole, and says that this is why.
final _refused = _ofx(_statement() + _statement(account: '00000000002'));

const _spreadsheet = 'Date;Amount;Text\n2026-11-03;10.00;Made-up movement\n';

const _account = BankAccount(
  id: 'acct-fr',
  name: 'Compte courant',
  iban: 'FR7699999000011234567890152',
  currency: 'EUR',
);

const _imported = 'Imported: 3 new entries, 0 already known, 0 to review.';
const _failed = 'The statement could not be imported. Nothing was added.';

/// A file the device can no longer open.
class _GoneFile extends XFile {
  _GoneFile() : super.fromData(Uint8List(0), name: 'releve.ofx');

  @override
  Future<int> length() async => throw StateError('the file is gone (test)');

  @override
  Future<Uint8List> readAsBytes() async => throw StateError('the file is gone (test)');
}

/// A server that does not take the statement, or that takes it and cannot keep its file.
class _Failing extends FakeBankStatementRepository {
  _Failing({required super.money, required this.atOriginal}) : super(today: DateTime.utc(2026, 12, 2));

  /// The statement is imported and only its file fails; false: the import itself fails, once.
  final bool atOriginal;
  var _importFails = true;

  @override
  Future<BankImportResult> importStatement(
    String workspaceId, {
    required BankStatement statement,
    required String sourceSha256,
    required String fileName,
    String? bankAccountId,
  }) {
    if (!atOriginal && _importFails) {
      _importFails = false;
      throw StateError('the server did not answer (test)');
    }
    return super.importStatement(
      workspaceId,
      statement: statement,
      sourceSha256: sourceSha256,
      fileName: fileName,
      bankAccountId: bankAccountId,
    );
  }

  @override
  Future<void> storeOriginal(String workspaceId, {required String sourceSha256, required List<int> bytes}) {
    if (atOriginal) throw StateError('the file could not be kept (test)');
    return super.storeOriginal(workspaceId, sourceSha256: sourceSha256, bytes: bytes);
  }
}

const _desk = Size(1440, 900);
const _phone = Size(390, 844);

/// Opens the statements through their real door, over a page, and picks [file].
Future<void> _importThroughTheDoor(
  WidgetTester tester,
  XFile file,
  Size size, {
  List<BankAccount> accounts = const [_account],
  FakeBankStatementRepository Function(DemoMoney money)? repository,
}) async {
  final money = DemoMoney();
  final bank = repository?.call(money) ?? FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 12, 2));
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        filePickerProvider.overrideWithValue((_) async => file),
        bankStatementRepositoryProvider.overrideWithValue(bank),
        bankAccountRepositoryProvider.overrideWithValue(FakeBankAccountRepository(bank, accounts: accounts)),
        invoicesProvider.overrideWith((ref) async => []),
        invoiceMatchesProvider.overrideWith((ref) async => {}),
      ],
      child: MaterialApp(
        theme: DeskiloTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          appBar: AppBar(title: const Text('Books')),
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const ValueKey('open-door'),
                onPressed: () => showBankStatementsSheet(
                  context,
                  workspaceId: 'ws-1',
                  currency: 'EUR',
                  canMatch: true,
                  canReconcile: true,
                ),
                child: const Text('Bank statements'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('open-door')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('bank-import')));
  await tester.pumpAndSettle();
}

XFile _picked(List<int> bytes, {String name = 'releve.ofx'}) => XFile.fromData(Uint8List.fromList(bytes), name: name);

Future<void> _pressImport(WidgetTester tester) async {
  final import = find.byKey(const ValueKey('bank-preview-import'));
  await tester.ensureVisible(import);
  await tester.tap(import);
  await tester.pumpAndSettle();
}

void main() {
  const places = [
    (_desk, TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux})),
    (_phone, TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS})),
  ];
  for (final (size, platforms) in places) {
    testWidgets('a refused file says why, where it can be seen ($size)', variant: platforms, (tester) async {
      await _importThroughTheDoor(tester, _picked(_refused), size);
      expect(
        find
            .text('The file holds several accounts. Export one file per account at the bank. Nothing was imported.')
            .hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('an import says what it added, where it can be seen ($size)', variant: platforms, (tester) async {
      await _importThroughTheDoor(tester, _picked(_good), size);
      await _pressImport(tester);
      expect(find.text(_imported).hitTestable(), findsOneWidget);
    });
  }

  testWidgets('a file that cannot be opened says so', (tester) async {
    await _importThroughTheDoor(tester, _GoneFile(), _desk);
    expect(find.text(_failed).hitTestable(), findsOneWidget);
  });

  testWidgets('a spreadsheet with no bank account to import into says to add one', (tester) async {
    await _importThroughTheDoor(
      tester,
      _picked(utf8.encode(_spreadsheet), name: 'releve.csv'),
      _desk,
      accounts: const [],
    );
    await tester.tap(find.byKey(const ValueKey('bank-format-csv')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bank-format-read')));
    await tester.pumpAndSettle();
    expect(
      find.text('Add the bank account first, under Settings › Master data › Bank accounts.').hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('a save that fails ends its wait with a sentence, and can be sent again', (tester) async {
    await _importThroughTheDoor(
      tester,
      _picked(_good),
      _desk,
      repository: (money) => _Failing(money: money, atOriginal: false),
    );
    await _pressImport(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.descendant(of: find.byKey(const ValueKey('form-sheet-error')), matching: find.text(_failed)).hitTestable(),
      findsOneWidget,
    );

    await _pressImport(tester);
    expect(find.text(_imported).hitTestable(), findsOneWidget);
  });

  testWidgets('a statement whose file could not be kept says that it is imported', (tester) async {
    await _importThroughTheDoor(
      tester,
      _picked(_good),
      _desk,
      repository: (money) => _Failing(money: money, atOriginal: true),
    );
    await _pressImport(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const ValueKey('bank-preview-import')), findsNothing, reason: 'the preview closed');
    expect(
      find.text('$_imported The file itself could not be kept. Import the same file again to keep it.').hitTestable(),
      findsOneWidget,
    );
  });
}
