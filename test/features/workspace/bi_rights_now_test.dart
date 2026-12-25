// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A right taken away while an answer or a file is on its way: the refusal stays, no row comes after it and no file leaves.
// What decides is what the reader may do at that moment, not when the button was drawn.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_snapshot.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/session_kpi_rows.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_export_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/providers/bi_class_names.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/session_rows_providers.dart';
import 'package:deskilo/features/workspace/providers/workbook_export_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/bi_report_fixture.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

const _forbidden = 'You may not export these figures';
const _off = 'Exporting this kind of file is switched off in this workspace.';
const _notMade = 'The PDF could not be made.';
const _onlyAna = (by: 'practitioner', value: 'ana');

/// What a reader holds, changed while a page stands open.
class _Held<T> extends Notifier<Set<T>> {
  _Held(this._all);

  final Set<T> _all;

  @override
  Set<T> build() => _all;

  /// Takes [one] away.
  void take(T one) => state = {...state}..remove(one);
}

final _rights = NotifierProvider<_Held<WorkspacePermission>, Set<WorkspacePermission>>(
  () => _Held(WorkspacePermission.values.toSet()),
);
final _functions = NotifierProvider<_Held<WorkspaceFeature>, Set<WorkspaceFeature>>(
  () => _Held(const {
    WorkspaceFeature.workspaceOverview,
    WorkspaceFeature.sessions,
    WorkspaceFeature.pdfExport,
    WorkspaceFeature.dataExport,
  }),
);

/// What the server answers [r]: the same places taken for each figure of the classes, one amount in pounds.
Map<String, Object?> _answer(BiBatchRequest r) => {
  'ok': true,
  'metric_id': r.metricId,
  'metric_version': 1,
  'result': {
    'cut': r.sessions!.cut?.name,
    'computed_at': '2026-07-10T12:00:00Z',
    'parts_overlap': false,
    'quality': <String>[],
    'reasons': <String>[],
    if (isSessionSalesKpi(r.metricId))
      'currencies': [
        {
          'currency': 'GBP',
          'invoiced_minor': 6000,
          'received_minor': 6000,
          'value_minor': 6000,
          'not_used_minor': 0,
          'not_allocated_minor': 0,
          'parts': <Object?>[],
        },
      ]
    else ...{
      'from': '2026-06-29T00:00:00Z',
      'to': '2026-07-06T00:00:00Z',
      'figures': {
        for (final id in heldKpiIds) id: {'numerator': 39, 'denominator': 52},
      },
      'others': null,
      'parts': <Object?>[],
    },
  },
};

/// The figures and the export; it counts what it is asked, and answers nothing while it is [down].
class _Server implements KpiBatchReader, BiExportRepository {
  bool down = false;

  /// The figures asked for, each with its filter.
  final asked = <(String, String?)>[];

  @override
  Future<List<BiBatchEntry>> read(String workspaceId, List<BiBatchRequest> requests) async {
    asked.addAll([for (final r in requests) (r.metricId, r.sessions?.filterBy?.name)]);
    if (down) throw StateError('no answer');
    return [for (final r in requests) biBatchEntryFromJson(r, _answer(r))];
  }

  @override
  Future<Object?> snapshot(
    String workspaceId, {
    required List<BiBatchRequest> requests,
    required BiExportFormat format,
    String? reportId,
    int? reportRevision,
  }) async => requests.any((r) => r.metricId == 'finance.invoiced') ? fixtureAnswerOf(
    requests,
    workspaceId: workspaceId,
    format: format,
    hash: 'ab12' * 16,
    shift: 0,
    computedAt: '2026-07-10T12:00:00Z',
  ) : {
    'computed_at': '2026-07-10T12:00:00Z',
    'workspace_id': workspaceId,
    'hash': 'ab12' * 16,
    'format': format.name,
    'results': [
      for (final r in requests) {'request_key': r.key, ..._answer(r)},
    ],
  };
}

/// One invoice behind an amount, and a second one that waits for [gate].
class _Rows implements SessionRowsRepository {
  final gate = Completer<void>();

  @override
  Future<SessionRowsPage> page(
    String workspaceId,
    String metricId, {
    required DateTime from,
    required DateTime to,
    BiFigureFilter? filter,
    Object? after,
  }) async {
    if (after != null) await gate.future;
    return sessionRowsFromJson({
      'rows': [
        {
          'at': '2026-07-01T09:00:00Z',
          'kind': 'pass',
          'amount_minor': 3000,
          'currency': 'GBP',
          'number': after == null ? 'INV-1' : 'INV-2',
          'open': false,
          'day_only': false,
          'session_id': null,
          'service': 'Yoga',
        },
      ],
      'next': after == null ? 1 : null,
      'withheld': false,
    }, metricId);
  }
}

/// The analysis page of the week, with its export.
class _Page {
  _Page(this.tester);

  final WidgetTester tester;
  final server = _Server();
  final rows = _Rows();
  final saved = <Uint8List>[];

  /// Opens the cards of [cards], each narrowed as named; [sections] shows the cards themselves too.
  Future<void> open(
    Map<String, BiFigureFilter?> cards, {
    bool sections = false,
    Map<String, String> period = const {'grain': 'week', 'at': '2026-W27'},
    FileDeliveryMode delivery = FileDeliveryMode.direct,
  }) async {
    tester.view
      ..physicalSize = const Size(1440, 5000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final query = BiQueryContext.parse(period);
    final shown = [
      for (final MapEntry(key: id, value: filter) in cards.entries)
        (module: biModules.firstWhere((m) => m.id == id), filter: filter, unapplied: false, refused: false),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(clock: FixedClock(DateTime.utc(2026, 7, 10, 12))),
          biBatchReaderProvider.overrideWithValue(server),
          biExportRepositoryProvider.overrideWithValue(server),
          biClassNamesReaderProvider.overrideWith((ref, key) async => const {'ana': 'Ana'}),
          sessionRowsRepositoryProvider.overrideWithValue(rows),
          myPermissionsProvider.overrideWith((ref) => ref.watch(_rights)),
          enabledFeaturesSyncProvider.overrideWith((ref) => ref.watch(_functions)),
          fileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
            saved.add(bytes);
            return fileName;
          }),
          fileDeliveryModeProvider.overrideWithValue(delivery),
          typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
            saved.add(bytes);
            return SavedFile(fileName);
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  Consumer(
                    builder: (context, ref, _) => BiExportActions(
                      workspaceId: ref.watch(currentWorkspaceProvider).value?.id ?? '',
                      openId: null,
                      query: query,
                      modules: [for (final c in shown) c.module],
                      cards: shown,
                    ),
                  ),
                  if (sections)
                    for (final c in shown) BiModuleSection(module: c.module, query: query, card: c),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer get _container => ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  /// Takes a right or a function of the workspace away while the page stands open.
  Future<void> take({WorkspacePermission? right, WorkspaceFeature? function}) async {
    if (right != null) _container.read(_rights.notifier).take(right);
    if (function != null) _container.read(_functions.notifier).take(function);
    await tester.pump();
  }

  /// Presses what carries [key].
  Future<void> tap(String key) async {
    await tester.tap(find.byKey(ValueKey(key)).first);
    await tester.pumpAndSettle();
  }

  /// Waits, in real time, for a file or for [words] on the page.
  Future<void> answered(String words) async {
    await untilRealAndPumped(
      tester,
      () => saved.isNotEmpty || find.textContaining(words).evaluate().isNotEmpty,
      what: 'a file, or "$words"',
    );
    await tester.pumpAndSettle();
  }

  /// Opens the export and takes its preview as [format].
  Future<void> preview(BiExportFormat format) async {
    await tap('bi-export-report');
    await tap('bi-export-format-${format.name}');
    await tap('bi-export-take');
  }

  /// Presses for the page's own PDF while the server is down, which says that it was not made.
  Future<void> failOnce() async {
    server.down = true;
    await tap('bi-export-pdf');
    await answered(_notMade);
    expect(find.text(_notMade), findsOneWidget);
    server
      ..down = false
      ..asked.clear();
  }
}

void main() {
  setUpAll(initializeDateFormatting);

  for (final (id, right) in [
    (salesInvoicedKpiId, WorkspacePermission.viewFinances),
    (sessionsValueKpiId, WorkspacePermission.viewPersonalData),
  ]) {
    testWidgets('${right.name} taken away while the next page is on its way: the refusal stays and no row comes', (tester) async {
      final page = _Page(tester);
      await page.open({id: null}, sections: true);
      await page.tap('bi-session-rows-$id');
      expect(find.textContaining('INV-1', findRichText: true), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('session-rows-more')));
      await tester.pump();
      await page.take(right: right);
      await tester.pumpAndSettle();
      expect(find.textContaining('INV-', findRichText: true), findsNothing);
      page.rows.gate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('INV-', findRichText: true), findsNothing);
      expect(find.byKey(const ValueKey('session-rows-more')), findsNothing);
    });
  }

  for (final (gone, right, function, words) in [
    ('the right to export', WorkspacePermission.exportData, null, _forbidden),
    ('the PDF export', null, WorkspaceFeature.pdfExport, _off),
  ]) {
    testWidgets("$gone taken away after a failure of the page's own PDF: Try again asks nothing and makes no file", (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(const {fillRateKpiId: null});
      await page.failOnce();
      await page.take(right: right, function: function);
      await page.tap('bi-export-pdf-retry');
      await page.answered(words);
      expect(page.saved, isEmpty);
      expect(page.server.asked, isEmpty);
      expect(find.textContaining(words), findsOneWidget);
      expect(find.byKey(const ValueKey('bi-export-pdf-retry')), findsNothing);
    });

    testWidgets("$gone taken away while the page's own PDF is being made: it is not handed over", (tester) async {
      final page = _Page(tester);
      await page.open(const {fillRateKpiId: null});
      await tester.runAsync(() => tester.tap(find.byKey(const ValueKey('bi-export-pdf'))));
      await page.take(right: right, function: function);
      await page.answered(words);
      expect(page.saved, isEmpty);
      expect(find.textContaining(words), findsOneWidget);
    });

    testWidgets('$gone taken away while a file of the export is being made: it is not handed over', (tester) async {
      final page = _Page(tester);
      await page.open(const {fillRateKpiId: null});
      await page.preview(BiExportFormat.pdf);
      await tester.runAsync(() => tester.tap(find.byKey(const ValueKey('bi-export-save'))));
      await page.take(right: right, function: function);
      await page.answered(words);
      expect(page.saved, isEmpty);
      expect(find.textContaining(words), findsOneWidget);
      expect(find.byKey(const ValueKey('bi-export-save')), findsNothing);
    });
  }

  testWidgets("the right to people taken away after a failure: Try again leaves one teacher's card out, unasked", (
    tester,
  ) async {
    final page = _Page(tester);
    await page.open(const {fillRateKpiId: _onlyAna, attendanceKpiId: null});
    await page.failOnce();
    await page.take(right: WorkspacePermission.viewPersonalData);
    await tester.tap(find.byKey(const ValueKey('bi-export-pdf-retry')));
    await page.answered(_forbidden);
    expect(pdfPageLines(page.saved.single).join(' '), isNot(contains('Teacher:')));
    // the figures of the classes come in one answer, under any of their names: what tells the questions apart is the filter
    expect({for (final (_, by) in page.server.asked) by}, {null});
  });

  testWidgets('the right to people taken away while a PDF with one teacher is being made: it is not handed over', (
    tester,
  ) async {
    final page = _Page(tester);
    await page.open(const {fillRateKpiId: _onlyAna, attendanceKpiId: null});
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('bi-export-pdf')));
      await untilReal(() async {
        await tester.pump();
        return page.server.asked.any((a) => a.$2 != null);
      }, what: 'the question for the teacher');
    });
    await page.take(right: WorkspacePermission.viewPersonalData);
    await page.answered(_forbidden);
    expect(page.saved, isEmpty);
    expect(find.textContaining(_forbidden), findsOneWidget);
  });

  testWidgets('the data export switched off after the preview: Save says so and writes nothing', (tester) async {
    final page = _Page(tester);
    await page.open(const {fillRateKpiId: null});
    await page.preview(BiExportFormat.csv);
    await page.take(function: WorkspaceFeature.dataExport);
    await page.tap('bi-export-save');
    expect(page.saved, isEmpty);
    expect(find.textContaining(_off), findsOneWidget);
  });

  for (final gone in [true, false]) {
    testWidgets('what was invoiced, previewed: Save ${gone ? 'after the right to the finances is taken away writes nothing' : 'with the right writes the file'}', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(const {'finance.invoiced': null}, period: const {'grain': 'month', 'at': '2026-06'});
      await page.preview(BiExportFormat.csv);
      expect(find.byKey(const ValueKey('bi-export-save')), findsOneWidget);
      if (gone) await page.take(right: WorkspacePermission.viewFinances);
      await page.tap('bi-export-save');
      expect(page.saved, hasLength(gone ? 0 : 1));
      expect(find.textContaining(_forbidden), gone ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('the right to export taken away while a person chooses where a file goes: it goes nowhere', (tester) async {
    final page = _Page(tester);
    await page.open(const {fillRateKpiId: null}, delivery: FileDeliveryMode.exportChooser);
    await page.preview(BiExportFormat.csv);
    await tester.tap(find.byKey(const ValueKey('bi-export-save')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await page.take(right: WorkspacePermission.exportData);
    await tester.tap(find.byKey(const ValueKey('file-export-keep')));
    await tester.pumpAndSettle();
    expect(page.saved, isEmpty);
    expect(find.textContaining(_forbidden), findsOneWidget);
  });
}
