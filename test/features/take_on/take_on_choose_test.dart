// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from "Choose a file" to the server: what the task says about a file, why one cannot be read, and that a file
// is handed over once, also after a lost connection.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/files/file_drop_backend.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/files/picked_file_limits.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/take_on/application/take_on_request_id.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/presentation/take_on_file_task.dart';
import 'package:deskilo/features/take_on/presentation/take_on_problem_text.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_drop.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'take_on_wire.dart';

final _en = AppLocalizationsEn();
const _phone = Size(390, 844);
const _desk = Size(1440, 900);
const _template = ValueKey('take-on-template-customers');

/// A server that hears what is handed over and can fail before it answers.
class _Server extends InMemoryTakeOnRepository {
  final staged = <TakeOnFile>[];
  final requestIds = <String>[];

  /// What the next calls meet, one after the other; null for an answer.
  List<TakeOnFailure?> failures = [];

  /// What an answer waits for, or null.
  Completer<void>? wait;

  /// Whether the stored answer says that the file was taken back.
  bool takenBack = false;

  @override
  Future<TakeOnStanding> stage(String workspaceId, TakeOnFile file, {required String requestId}) async {
    staged.add(file);
    requestIds.add(requestId);
    await wait?.future;
    final answer = await super.stage(workspaceId, file, requestId: requestId);
    if (failures.isNotEmpty) {
      if (failures.removeAt(0) case final failure?) throw failure;
    }
    if (!takenBack || requestId != takeOnRequestId(file)) return answer;
    return TakeOnStanding(
      batchId: answer.batchId,
      kind: answer.kind,
      fileName: answer.fileName,
      state: TakeOnState.undone,
      counts: answer.counts,
      left: 0,
      toWrite: 0,
      written: 0,
      replayed: true,
    );
  }
}

/// A text a spreadsheet saved.
Uint8List _csv(String text) => utf8.encode(text);

/// A workbook with a note above the titles, three customers and a second sheet.
Uint8List _threeCustomers() => Uint8List.fromList(
  buildXlsx([
    XlsxSheet(
      name: 'Customers',
      rows: [
        const ['# from the old system'],
        [_en.takeOnColumnKey, _en.exportColumnNameCompany],
        const ['1001', 'Atelier Martin'],
        const ['1002', 'Café Rose'],
        const ['1003', 'Studio Nord'],
      ],
    ),
    const XlsxSheet(
      name: 'Prices',
      rows: [
        ['x'],
      ],
    ),
  ]),
);

/// The page of a person with the right for customers alone. The picker hands over [files] one after the other, and
/// saving a file ends as [saves] say, one after the other.
Future<_Server> _open(
  WidgetTester tester, {
  Size size = _phone,
  List<(String, Uint8List)> files = const [],
  FakeFileDrop? drop,
  int? maxBytes,
  List<SaveOutcome> saves = const [],
}) async {
  final server = _Server();
  final left = [...files];
  final outcomes = [...saves];
  await pumpApp(
    tester,
    null,
    router: takeOnRouter(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.manageBillingCustomers}),
      takeOnRepositoryProvider.overrideWithValue(server),
      workspaceUnitListProvider('ws-1').overrideWith((ref) async => builtInUnits),
      filePickerProvider.overrideWithValue((_) async {
        if (left.isEmpty) return null;
        final (name, bytes) = left.removeAt(0);
        return FakeDroppedFile(name, bytes: bytes);
      }),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async => outcomes.removeAt(0)),
      if (maxBytes != null) pickedFileLimitProvider(PickedFileKind.takeOn).overrideWithValue(maxBytes),
      ...?drop?.overrides(),
    ],
  );
  await tester.pumpAndSettle();
  return server;
}

/// Presses **Choose a file** on the card of the customers.
Future<void> _choose(WidgetTester tester) => _press(tester, const ValueKey('take-on-choose-customers'));

Future<void> _press(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// What stands in the task.
Finder _inTask(Finder what) => find.descendant(of: find.byKey(const ValueKey('take-on-file-task')), matching: what);

/// The texts of the list below the sentences of a problem.
List<String> _texts(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(_inTask(find.byType(Text)))) text.data!,
];

const _check = ValueKey('take-on-check');
const _other = ValueKey('take-on-choose-other');

void main() {
  for (final (size, dropped) in [(_phone, false), (_desk, true)]) {
    testWidgets(
      '${size.width}: a file with three lines is ${dropped ? 'dropped' : 'picked'}, read and handed over once',
      (tester) async {
        final drop = FakeFileDrop();
        final server = await _open(
          tester,
          size: size,
          files: [('customers.xlsx', _threeCustomers())],
          drop: dropped ? drop : null,
        );
        if (dropped) {
          drop.drop(DroppedItems([FakeDroppedFile('customers.xlsx', bytes: _threeCustomers())]));
          await tester.pumpAndSettle();
        } else {
          await _choose(tester);
        }
        expect(find.text(_en.takeOnCheckTitle), findsOneWidget);
        expect(_texts(tester), [
          'customers.xlsx',
          'Customers, 3 lines',
          'Row 1 is a note and is not read.',
          'Another sheet holds something and is not read: Prices. To bring it as well, save it as a file of its own.',
        ]);
        expect(find.byType(TakeOnFileTask), findsOneWidget);
        expect(server.staged, isEmpty, reason: 'nothing is sent before the person says so');

        await tester.tap(find.text('Check 3 lines'));
        await tester.pumpAndSettle();
        expect(server.staged.single.kind, TakeOnKind.customers);
        expect(
          [for (final line in server.staged.single.lines) line.toRow()],
          [
            {'line': '3', 'key': '1001', 'company': 'Atelier Martin'},
            {'line': '4', 'key': '1002', 'company': 'Café Rose'},
            {'line': '5', 'key': '1003', 'company': 'Studio Nord'},
          ],
        );
        expect(find.text(_en.takeOnCheckTitle), findsNothing);
        expect(find.text('customers.xlsx'), findsOneWidget, reason: 'the list was read again');
      },
    );
  }

  final key = _en.takeOnColumnKey;
  final company = _en.exportColumnNameCompany;
  final empty = Uint8List.fromList(
    buildXlsx([
      XlsxSheet(
        name: 'First',
        rows: [
          [key, company],
        ],
      ),
      const XlsxSheet(
        name: 'Second',
        rows: [
          ['x'],
        ],
      ),
    ]),
  );
  final problems = <String, (String, Uint8List, List<String>)>{
    'a picture': (
      'photo.csv',
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0]),
      [_en.takeOnNoTable],
    ),
    'an old or locked workbook': (
      'old.xls',
      Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, ...List.filled(600, 0)]),
      [_en.takeOnOldOrLocked],
    ),
    'a workbook that breaks off': (
      'half.xlsx',
      Uint8List.fromList(_threeCustomers().sublist(0, 400)),
      [_en.takeOnDamaged],
    ),
    'a quote that never ends': ('open.csv', _csv('$key;$company\n1;"A\n2;B\n3;C\n'), [_en.takeOnOpenQuote('2')]),
    'titles nobody knows': (
      'titles.csv',
      _csv('$company;$company;Shoe size;\nA;B;42;x\n'),
      [
        _en.takeOnHeadings('1'),
        _en.takeOnHeadingsMissing,
        key,
        _en.takeOnHeadingsUnknown,
        'Column C: Shoe size',
        'Column D, without a title',
        _en.takeOnHeadingsRepeated,
        'Column B: $company',
      ],
    ),
    'no line': ('empty.csv', _csv('$key;$company\n'), [_en.takeOnNoLines]),
    'no line on the first sheet': ('sheets.xlsx', empty, [_en.takeOnNoLinesSheets, 'Second']),
  };
  for (final MapEntry(key: name, value: (fileName, bytes, said)) in problems.entries) {
    testWidgets('$name says why, offers another file and the template, and sends nothing', (tester) async {
      final server = await _open(tester, files: [(fileName, bytes), ('customers.xlsx', _threeCustomers())]);
      await _choose(tester);
      expect(_texts(tester), [fileName, ...said]);
      expect(find.byKey(_check), findsNothing);
      expect(find.byKey(_template), findsNWidgets(2), reason: 'on the card and in the task');
      await _press(tester, _other);
      expect(find.text('Customers, 3 lines'), findsOneWidget, reason: 'the next file stands in the same task');
      expect(server.staged, isEmpty);
    });
  }

  for (final size in [_phone, _desk]) {
    testWidgets('${size.width}: what became of the template stands inside the task, on the card it is a notice', (
      tester,
    ) async {
      await _open(
        tester,
        size: size,
        files: [('empty.csv', _csv('$key;$company\n')), ('customers.xlsx', _threeCustomers())],
        saves: const [SavedFile('first.xlsx'), SaveFailed(SaveFailure.noStorage), SavedFile('second.xlsx')],
      );
      await _press(tester, _template);
      expect(find.widgetWithText(SnackBar, _en.commonSavedTo('first.xlsx')), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
      await tester.pumpAndSettle();

      await _choose(tester);
      final task = find.byWidgetPredicate((w) => w is TakeOnFileTask);
      final button = find.descendant(of: task, matching: find.byKey(_template));
      final refused = _en.fileSaveFailedBecause(_en.fileSaveFailureNoStorage);
      final red = Theme.of(tester.element(task)).colorScheme.error;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(_texts(tester), ['empty.csv', _en.takeOnNoLines, refused]);
      expect(tester.widget<Text>(_inTask(find.text(refused))).style?.color, red);
      expect(find.byType(SnackBar), findsNothing);

      await tester.tap(button);
      await tester.pumpAndSettle();
      final saved = _en.commonSavedTo('second.xlsx');
      expect(_texts(tester), ['empty.csv', _en.takeOnNoLines, saved]);
      expect(tester.widget<Text>(_inTask(find.text(saved))).style?.color, isNot(red));
      expect(find.byType(SnackBar), findsNothing);

      await _press(tester, _other);
      expect(find.text('Customers, 3 lines'), findsOneWidget);
      expect(find.text(saved), findsNothing, reason: 'it was about the file before');
    });
  }

  testWidgets('a file over the limit of bytes is refused before it is read, and choosing none keeps what is shown', (
    tester,
  ) async {
    final server = await _open(tester, files: [('big.csv', _csv('$key;$company\n1;A\n'))], maxBytes: 8);
    await _choose(tester);
    expect(_texts(tester), ['big.csv', _en.takeOnTooLarge]);
    await _press(tester, _other);
    expect(_texts(tester), ['big.csv', _en.takeOnTooLarge]);
    expect(server.staged, isEmpty);
  });

  testWidgets('25 lost cells: ten are named, and 15 more', (tester) async {
    final lines = [for (var i = 1; i <= 25; i++) '4.00638E+12;Company $i'];
    await _open(tester, files: [('long.csv', _csv('$key;$company\n${lines.join('\n')}\n'))]);
    await _choose(tester);
    expect(_texts(tester), [
      'long.csv',
      _en.takeOnLostDigits,
      for (var row = 2; row <= 11; row++) 'Row $row, $key: 4.00638E+12',
      'and 15 more',
    ]);
  });

  test('every sort of problem has its sentences, and at most ten cells are named in all', () {
    List<TakeOnSaid> said(TakeOnProblem problem) => takeOnProblemText(_en, problem, (n) => '$n');
    List<TakeOnCell> cells(int count, String text) => [
      for (var i = 0; i < count; i++) TakeOnCell(i + 2, 'Price', text),
    ];
    expect(said(const TakeOnUnknownLetters()).single.text, _en.takeOnUnknownLetters);
    final mixed = said(
      TakeOnMixedDecimals(points: cells(9, '12.5'), commas: cells(2, '12,5'), open: cells(1, '1.234')),
    );
    expect(
      [for (final part in mixed) part.text],
      [_en.takeOnMixed, _en.takeOnMixedOpen, _en.takeOnMixedPoints, _en.takeOnMixedCommas],
    );
    expect(mixed[1].about, ['Row 2, Price: 1.234']);
    expect(mixed[2].about, ['Row 2, Price: 12.5', 'Row 3, Price: 12.5', 'Row 4, Price: 12.5', 'and 6 more']);
    final lost = said(
      TakeOnLostCells([
        for (final cell in cells(1, '#N/A')) (cell, TakeOnCellProblem.error),
        for (final cell in cells(1, '')) (cell, TakeOnCellProblem.noResult),
      ]),
    );
    expect([for (final part in lost) part.text], [_en.takeOnLostNoResult, _en.takeOnLostError]);
    expect([for (final part in lost) ...part.about], ['Row 2, Price', 'Row 2, Price: #N/A']);
  });

  test('a number that could be read two ways is named with the way it is read', () {
    TakeOnFile file(List<TakeOnCell> cells) =>
        TakeOnFile(kind: TakeOnKind.items, name: 'a.csv', sha256: '', lines: const [], readByFormat: cells);
    List<String> notes(String locale, List<TakeOnCell> cells) =>
        takeOnFileNotes(_en, file(cells), locale: locale, number: (n) => '$n');
    const point = TakeOnCell(5, 'Price', '1.234');
    expect(notes('de', [point]).single, startsWith('1.234 (row 5, Price) is read as 1234,'));
    expect(notes('en', [point]).single, contains('is read as a number with three decimals'));
    expect(notes('de', [point, point]).single, startsWith('2 numbers are written like 1.234 (row 5, Price).'));
    expect(notes('de', const []), isEmpty);
  });

  testWidgets('the connection is lost: the task stays, and the second press uses the same request id', (tester) async {
    final server = await _open(tester, files: [('customers.xlsx', _threeCustomers())]);
    server.failures = [const TakeOnNotReached(TransportFailure('gone')), null];
    await _choose(tester);
    await _press(tester, _check);
    expect(find.text(_en.takeOnNotReached), findsOneWidget);
    expect(find.text('Customers, 3 lines'), findsOneWidget);
    await _press(tester, _check);
    expect(find.text(_en.takeOnCheckTitle), findsNothing);
    expect(server.requestIds, hasLength(2));
    expect(server.requestIds.toSet(), hasLength(1));
    expect(await server.batches('ws-1'), hasLength(1), reason: 'the server had it already the first time');
  });

  testWidgets('while the file is on its way the task stays, whatever is pressed', (tester) async {
    final server = await _open(tester, files: [('customers.xlsx', _threeCustomers())]);
    final answer = server.wait = Completer<void>();
    await _choose(tester);
    await tester.tap(find.byKey(_check));
    await tester.pump();
    await tester.tap(find.byKey(_check), warnIfMissed: false);
    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(_en.takeOnCheckTitle), findsOneWidget);
    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text(_en.takeOnCheckTitle), findsNothing);
    expect(server.staged, hasLength(1));
  });

  testWidgets('a file that was taken back is handed over by a new request', (tester) async {
    final server = await _open(tester, files: [('customers.xlsx', _threeCustomers())]);
    server.takenBack = true;
    await _choose(tester);
    await _press(tester, _check);
    expect(server.requestIds, hasLength(2));
    expect(server.requestIds.first, takeOnRequestId(server.staged.first));
    expect(server.requestIds.last, isNot(server.requestIds.first));
    expect(find.text(_en.takeOnCheckTitle), findsNothing);
  });

  test('every way a step stops has a sentence', () {
    String said(TakeOnFailure failure) => takeOnFailureText(_en, failure, (n) => '$n');
    expect(
      said(const TakeOnRefused(TakeOnRefusal.rowsTooMany, rows: 9000, max: 5000)),
      _en.takeOnFileTooManyOf('9000', '5000'),
    );
    expect(said(const TakeOnRefused(TakeOnRefusal.rowsUnknownColumns)), _en.takeOnFileUnknownColumns);
    expect(said(const TakeOnNotAllowed()), _en.refusalPermission);
    expect(said(const TakeOnNeverDone(3)), _en.takeOnNeverDone(3, '3'));
    expect(said(const TakeOnFailed(TransportFailure('x', nothingDone: true))), _en.failureServerTooSlow);
    expect(said(const TakeOnFailed(Defect('x'))), contains(_en.kitCommitFailed));
  });
}
