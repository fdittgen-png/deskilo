// SPDX-License-Identifier: AGPL-3.0-or-later
//
// No word of the page is cut on a phone, in any language, measured in the app's own font and look.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/features/take_on/application/take_on_hand_over.dart';
import 'package:deskilo/features/take_on/application/take_on_run.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_in_use.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_repository.dart';
import 'package:deskilo/features/take_on/presentation/take_on_file_screen.dart';
import 'package:deskilo/features/take_on/presentation/take_on_screen.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_drop.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;
import 'take_on_wire.dart';

/// Six files in six states, the names as long as the ones people give.
List<TakeOnBatch> _files() => [
  for (final (i, (name, kind, state, counts, waiting)) in const [
    ('Kundenstamm Export 2026-12-18 (Kopie 2).xlsx', TakeOnKind.customers, TakeOnState.staged, TakeOnCounts(rows: 1195, accepted: 1180, refused: 15), null),
    ('artikel.csv', TakeOnKind.items, TakeOnState.applying, TakeOnCounts(rows: 1200, accepted: 1180, refused: 15, known: 5), 780),
    ('lieferanten.xlsx', TakeOnKind.suppliers, TakeOnState.applied, TakeOnCounts(rows: 1200, accepted: 1180, refused: 15, known: 5), null),
    ('kunden-alt.xlsx', TakeOnKind.customers, TakeOnState.staged, TakeOnCounts(rows: 800), null),
    ('bestand.xlsx', TakeOnKind.stock, TakeOnState.undoing, TakeOnCounts(rows: 40, accepted: 40), null),
    ('kunden-test.xlsx', TakeOnKind.customers, TakeOnState.undone, TakeOnCounts(rows: 40, accepted: 40), null),
  ].indexed)
    TakeOnBatch(
      id: '$i',
      kind: kind,
      fileName: name,
      state: state,
      counts: counts,
      waiting: waiting,
      broughtAt: DateTime.utc(2026, 12, 20 - i, 9, 12),
    ),
];

/// A business that brought [files].
class _Files extends InMemoryTakeOnRepository {
  _Files(this.files);

  final List<TakeOnBatch> files;

  @override
  Future<List<TakeOnBatch>> batches(String workspaceId) async => files;

  /// The first look at a file: the server has not answered yet.
  @override
  Future<TakeOnStanding> check(String workspaceId, String batchId) => Completer<TakeOnStanding>().future;
}

/// A workbook with customers, notes and other sheets, under the machine names of the columns.
final _read = Uint8List.fromList(
  buildXlsx([
    XlsxSheet(
      name: 'A',
      rows: [
        const ['# 1'],
        const ['# 2'],
        const ['key', 'company'],
        for (var i = 0; i < 1200; i++) ['$i', 'Company $i'],
      ],
    ),
    const XlsxSheet(name: 'Ansprechpartner und Notizen', rows: [['x']]),
    const XlsxSheet(name: 'Preise', rows: [['x']]),
  ]),
);

/// A text whose numbers a spreadsheet has cut short.
final _lost = utf8.encode('key;company\n${[for (var i = 0; i < 25; i++) '4.00638E+12;Company $i'].join('\n')}\n');

/// Every text on the screen that is cut.
List<String> _cut() => [
  for (final e in find.byType(RichText).evaluate())
    if (e.renderObject case final RenderParagraph box when box.hasSize && box.didExceedMaxLines) box.text.toPlainText(),
];

/// The page of a business with [files] for whoever may bring every kind, in the app's own look. The picker hands over
/// a workbook that is read, then a text with lost cells. [server] stands in for the one that only lists [files].
Future<void> _pump(
  WidgetTester tester,
  Locale locale,
  Size size,
  List<TakeOnBatch> files, {
  Widget page = const TakeOnScreen(),
  TakeOnRepository? server,
}) async {
  final chosen = [('Kundenstamm Export 2026-12-18 (Kopie 2).xlsx', _read), ('kunden.csv', _lost)];
  await pumpApp(
    tester,
    Theme(data: DeskiloTheme.light(), child: page),
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(),
      takeOnRepositoryProvider.overrideWithValue(server ?? _Files(files)),
      filePickerProvider.overrideWithValue((_) async {
        final (name, bytes) = chosen.removeAt(0);
        return FakeDroppedFile(name, bytes: bytes);
      }),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('${locale.languageCode}: no word is cut at 390', (tester) async {
      await _pump(tester, locale, const Size(390, 2400), _files());
      expect(_cut(), isEmpty);
      expect(find.textContaining('Kundenstamm'), findsOneWidget);
    });

    testWidgets('${locale.languageCode}: no word of the page of a file is cut at 390', (tester) async {
      for (final file in _files()) {
        await _pump(
          tester,
          locale,
          const Size(390, 844),
          _files(),
          page: TakeOnFileScreen(key: ValueKey(file.id), fileId: file.id, missing: const SizedBox()),
        );
        expect(find.byKey(const ValueKey('take-on-standing')), findsOneWidget, reason: file.fileName);
        expect(_cut(), isEmpty, reason: file.fileName);
      }
    });

    testWidgets('${locale.languageCode}: no word of the way back is cut at 390', (tester) async {
      final records = KeptRecords();
      final server = TakeOnWire(records: records);
      final id = await tester.runAsync(() async {
        final id = await TakeOnHandOver(server).handOver('ws-1', suppliersFile(3));
        final run = TakeOnRun(server, 'ws-1');
        await run.open((await server.batches('ws-1')).single);
        await run.add();
        return id;
      });
      records.used['S2'] = TakeOnUse.values.toSet();
      final page = TakeOnFileScreen(fileId: id!, missing: const SizedBox());
      await _pump(tester, locale, const Size(390, 844), const [], page: page, server: server);

      await tester.tap(find.byKey(const ValueKey('take-on-more')));
      await tester.pumpAndSettle();
      expect(_cut(), isEmpty);
      await tester.tap(find.byKey(const ValueKey('take-on-take-back')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(_cut(), isEmpty);
      await tester.tap(find.byKey(const ValueKey('take-on-take-back-yes')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('take-on-in-use-3')), findsOneWidget);
      expect(_cut(), isEmpty);
    });

    testWidgets('${locale.languageCode}: no word of the task about a file is cut at 390', (tester) async {
      await _pump(tester, locale, const Size(390, 844), const []);
      final l10n = AppLocalizations.of(tester.element(find.byType(TakeOnScreen)))!;
      await tester.tap(find.byKey(const ValueKey('take-on-choose-customers')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.takeOnCheckTitle), findsOneWidget);
      expect(find.byKey(const ValueKey('take-on-check')), findsOneWidget);
      expect(_cut(), isEmpty);
      await tester.tap(find.byKey(const ValueKey('take-on-choose-other')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.takeOnLostDigits), findsOneWidget);
      expect(find.text(l10n.takeOnAndMore('15')), findsOneWidget);
      expect(_cut(), isEmpty);
    });
  }
}
