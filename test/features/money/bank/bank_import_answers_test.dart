// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant (#5136): an import of a bank file always answers where the person
// is looking, and the answer says what happened, why, and what to do. On the
// bank page (`BankStatementsScreen`, the address `/money/bank`) a refused
// file, a file that cannot be opened, a missing bank account and the
// confirmation of an import are said in the page's own content, with the
// file's name; a failure whose cause the app cannot tell names where to
// report it; a save that fails ends its wait with a sentence and can be sent
// again; a statement whose file could not be kept says that it is imported.
// The statement an import makes is chosen by itself: its movements are shown
// to be mapped, beside the statements at a desk and in their place on a phone.
//
// Every assertion on a sentence is `.hitTestable()`: a notice drawn under a
// sheet is found by `find.text` and seen by nobody.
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
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/screens/bank_statements_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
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

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Atelier',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

const _imported = 'Imported: 3 new entries, 0 already known, 0 to review.';

/// Where a failure the app cannot explain sends the person.
const _report =
    'The app could not determine the cause. If it happens again, report it at ${ProblemReport.issuesUrl} or write '
    'to ${ProblemReport.contact}.';
const _saveFailed =
    'The file was read, but saving the statement failed. Nothing was added. Import the same file again: no movement '
    'is imported twice. $_report';
const _unreadable =
    'The file could not be opened: this browser or device did not hand it over. Nothing was imported. Choose the '
    'file again; if it happens again, save it on this device and choose it from there. $_report';

/// What the page says of the file [name].
String _of(String sentence, {String name = 'releve.ofx'}) => '$name: $sentence';

/// A file the device can no longer open.
class _GoneFile extends XFile {
  _GoneFile() : super.fromData(Uint8List(0), name: 'releve.ofx', path: 'releve.ofx');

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

/// Opens the bank page and picks [file].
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
        currentWorkspaceProvider.overrideWith((ref) async => _workspace),
        myMemberProvider.overrideWith((ref) async => null),
        myPermissionsProvider.overrideWithValue(const {
          WorkspacePermission.issueInvoices,
          WorkspacePermission.recordOutgoingPayments,
        }),
      ],
      child: MaterialApp(
        theme: DeskiloTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const BankStatementsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('bank-import')));
  await tester.pumpAndSettle();
}

/// A picked file. Its name is given as its path too: off the web a file's name is read from its path.
XFile _picked(List<int> bytes, {String name = 'releve.ofx'}) =>
    XFile.fromData(Uint8List.fromList(bytes), name: name, path: name);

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
            .text(
              _of('The file holds several accounts. Export one file per account at the bank. Nothing was imported.'),
            )
            .hitTestable(),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('bank-page-map')), findsNothing, reason: 'nothing imported, nothing to map');
    });

    testWidgets('an import is followed by its movements to map ($size)', variant: platforms, (tester) async {
      await _importThroughTheDoor(tester, _picked(_good), size);
      expect(find.byKey(const ValueKey('bank-page-map')), findsNothing, reason: 'the preview first');
      await _pressImport(tester);
      // The statement just imported is chosen by itself: its three movements, each with where it stands.
      expect(find.byKey(const ValueKey('bank-page-map')).hitTestable(), findsOneWidget);
      expect(find.text('2 · Map the movements').hitTestable(), findsOneWidget);
      // What the statement says about itself stands on top, so a phone reaches the last movement by scrolling.
      expect(find.byKey(const ValueKey('bank-check')).hitTestable(), findsOneWidget);
      if (size != _desk) {
        await tester.drag(find.byKey(const ValueKey('bank-check')), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('PRLV SEPA ENERGIE PLUS'), findsOneWidget);
      expect(find.textContaining('To match'), findsNWidgets(2), reason: 'the two movements of money in');
      expect(find.textContaining('Money out, to reconcile'), findsOneWidget);
      if (size == _desk) {
        // Beside the statements, which keep saying what the import did.
        expect(find.text(_of(_imported)).hitTestable(), findsOneWidget);
        expect(find.byKey(const ValueKey('bank-import')).hitTestable(), findsOneWidget);
      } else {
        // On a phone the movements take the page; closing them returns to the statements and what the import did.
        expect(find.byKey(const ValueKey('bank-import')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('bank-lines-close')));
        await tester.pumpAndSettle();
        expect(find.text(_of(_imported)).hitTestable(), findsOneWidget);
        // "Map its movements" opens them again.
        await tester.tap(find.byKey(const ValueKey('bank-notice-map')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('bank-page-map')).hitTestable(), findsOneWidget);
      }
    });
  }

  testWidgets('on a tablet the movements stand at the left and what the chosen one may settle at the right', (tester) async {
    await _importThroughTheDoor(tester, _picked(_good), const Size(768, 1024));
    await _pressImport(tester);
    final movements = tester.getRect(find.byKey(const ValueKey('bank-check')));
    final candidates = tester.getRect(find.byKey(const ValueKey('bank-candidates')));
    expect(movements.right, lessThanOrEqualTo(candidates.left));
    expect(find.byKey(const ValueKey('bank-import')), findsNothing, reason: 'the movements take the page');
  });

  testWidgets('a file that cannot be opened says what happened, what to do and where to report it', (tester) async {
    await _importThroughTheDoor(tester, _GoneFile(), _desk);
    expect(find.text(_of(_unreadable)).hitTestable(), findsOneWidget);
  });

  testWidgets('with room, the page asks for a file or a statement where the movements will stand', (tester) async {
    await _importThroughTheDoor(tester, _picked(_refused), _desk);
    expect(find.text('1 · Load the file').hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-page-choose')).hitTestable(), findsOneWidget);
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
      find
          .text(_of('Add the bank account first, under Settings › Master data › Bank accounts.', name: 'releve.csv'))
          .hitTestable(),
      findsOneWidget,
    );
    // A refusal with no exception behind it is in the trace too: what is said is traced where it is said.
    expect(
      TraceLogger.instance.entries.where(
        (e) =>
            e.level == TraceLevel.warn &&
            e.message.contains('releve.csv: Add the bank account first'),
      ),
      isNotEmpty,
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
      find.descendant(of: find.byKey(const ValueKey('form-sheet-error')), matching: find.textContaining(_saveFailed)).hitTestable(),
      findsOneWidget,
    );

    await _pressImport(tester);
    expect(find.text(_of(_imported)).hitTestable(), findsOneWidget);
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
      find
          .text(_of('$_imported The file itself could not be kept. Import the same file again to keep it.'))
          .hitTestable(),
      findsOneWidget,
    );
  });
}
