// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the classes in an export: the numbers of the page's own row, the scope by its name, what is withheld or
// absent without a number in every format, and the refusal when a right is gone.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deskilo/core/demo/data/demo_bi_export_repository.dart';
import 'package:deskilo/core/demo/data/demo_session_kpi.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/data/fan_out_batch_reader.dart';
import 'package:deskilo/features/workspace/domain/bi_export_question.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_definition.dart';
import 'package:deskilo/features/workspace/domain/bi_report_export.dart';
import 'package:deskilo/features/workspace/domain/bi_report_print.dart';
import 'package:deskilo/features/workspace/domain/bi_report_snapshot.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:deskilo/features/workspace/domain/session_measure.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/bi_print_strings_l10n.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_export_sheet.dart';
import 'package:deskilo/features/workspace/providers/bi_class_names.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workbook_export_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/unavailable_kpi_repository.dart';

final _now = DateTime.utc(2026, 7, 10, 12);
const _week = BiPeriod(BiGrain.week, 2026, 27);
const _few = 'Figures of a few customers are not shown one by one.';

/// A class on [month]-[day] with [came] different customers, given by [teacher].
DemoCountedClass _held(int month, int day, int came, String teacher) => DemoCountedClass(
  service: (id: 'yoga', name: 'Yoga'),
  room: 'Blue room',
  startsAt: DateTime.utc(2026, month, day, 9),
  endsAt: DateTime.utc(2026, month, day, 10),
  teachers: [(id: teacher, name: 'Teacher $teacher')],
  offered: 12,
  came: came,
  notCome: 1,
  attendanceOpen: 0,
  cancelledLate: 0,
  waiting: 2,
  people: {for (var i = 0; i < came; i++) '$teacher$i'},
);

/// Ana teaches on both sides of the month's end; Dan has too few customers. In the week before, 16 of 24 places were
/// taken, 7 of Ana's 12.
final _classes = [
  _held(6, 23, 6, 'ana'), _held(6, 24, 8, 'cho'),
  _held(6, 29, 9, 'ana'), _held(7, 5, 7, 'ana'), _held(7, 2, 8, 'cho'), _held(7, 3, 1, 'dan'), //
];

Future<SessionsHeldKpi> _read(String _, {required DateTime from, required DateTime to, required SessionKpiQuery query}) async =>
    demoSessionsHeld(_classes, from: from, to: to, query: query, now: _now, timezone: 'UTC');

/// No amount is asked here.
class _NoFinance extends Fake implements FinanceKpiRepository {}

/// The export read of the Demo over [_classes].
DemoBiExportRepository _exports() => DemoBiExportRepository(
  seats: const UnavailableKpiRepository(),
  finance: _NoFinance(),
  now: () => _now,
  classes: const FanOutBatchReader(UnavailableKpiRepository(), null, null, _read),
);

/// The snapshot of the five figures in [period], narrowed to [teacher].
Future<BiReportSnapshot> _snapshot(String teacher, BiExportFormat format, {BiPeriod period = _week}) async {
  final plan = biSnapshotPlan(
    BiReportDefinition(
      period: const BiReportPeriod.relative(BiGrain.month, 0),
      filters: [BiReportFilter('practitioner', 'eq', teacher)],
      pages: [
        BiReportPage(
          id: 'p1',
          title: 'Classes',
          visuals: [
            for (final (i, id) in heldKpiIds.indexed)
              BiReportVisual.kpi(id: 'v$i', metricId: id, layout: BiVisualLayout(order: i)),
          ],
        ),
      ],
    ),
    period: period,
    seriesLength: 12,
    window: biInterval,
    limit: 60,
  );
  return biReportSnapshotOf(
    plan,
    await _exports().snapshot('ws', requests: plan.requests, format: format),
    source: const BiSnapshotSource(workspaceId: 'ws', workspaceName: 'Studio', reportName: 'Week'),
    format: format,
  );
}

final _words = biPrintStringsOf(AppLocalizationsEn(), 'en', wall: (at) => at, format: const AppFormat(locale: 'en', currencyCode: 'EUR', clock: ClockPref.h24));

/// The words of every cell of the first sheet of [xlsx].
String _workbookText(Uint8List xlsx) => [
  for (final f in ZipDecoder().decodeBytes(xlsx).files)
    if (f.name.endsWith('.xml')) utf8.decode(f.content as List<int>),
].join('\n');

/// The figures table of the CSV, one map per row by its column.
List<Map<String, String>> _csvRows(BiReportSnapshot s) {
  final text = utf8.decode(biExportCsv(s, _words.formats.metricTitle, words: _words).sublist(3));
  final lines = const LineSplitter().convert(text.split('\r\n\r\n').last.trim());
  List<String> cells(String line) => [
    for (final m in RegExp('(?:^|,)(?:"((?:[^"]|"")*)"|([^,]*))').allMatches(line)) m.group(1) ?? m.group(2)!,
  ];
  final head = cells(lines.first);
  return [for (final l in lines.skip(1)) Map.fromIterables(head, cells(l))];
}

/// The five cards of the classes.
final _cards = [for (final id in heldKpiIds) biModules.firstWhere((m) => m.id == id)];

/// Saves the page's own PDF and gives back the words a reader of it sees.
Future<String> _pagePdf(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('bi-export-pdf')));
    await untilReal(() async {
      await tester.pump();
      return _files.isNotEmpty;
    }, what: 'the PDF of the page');
  });
  await tester.pumpAndSettle();
  return pdfPageLines(_files.single).join(' ').replaceAll(RegExp(r'\s+'), ' ');
}

/// The rights of the reader, changed while the sheet is open.
class _Rights extends Notifier<Set<WorkspacePermission>> {
  @override
  Set<WorkspacePermission> build() => WorkspacePermission.values.toSet();

  /// Takes [right] away.
  void take(WorkspacePermission right) => state = {...state}..remove(right);
}

final _rights = NotifierProvider<_Rights, Set<WorkspacePermission>>(_Rights.new);

/// The files saved since the page was opened.
final _files = <Uint8List>[];

/// Opens the export of the page showing [period] cut by [by], its five cards narrowed to [filter], and takes its preview
/// as a CSV; without [preview] the page offers its own PDF alone.
Future<(ProviderContainer, List<String>)> _open(
  WidgetTester tester, {
  double width = 768,
  bool preview = true,
  String period = '2026-W27',
  String? by = 'service',
  BiFigureFilter? filter,
}) async {
  _files.clear();
  tester.view
    ..physicalSize = Size(width, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final saved = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(clock: FixedClock(_now)),
        myPermissionsProvider.overrideWith((ref) => ref.watch(_rights)),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.workspaceOverview,
          WorkspaceFeature.sessions,
          if (preview) WorkspaceFeature.dataExport else WorkspaceFeature.pdfExport,
        }),
        biBatchReaderProvider.overrideWithValue(const FanOutBatchReader(UnavailableKpiRepository(), null, null, _read)),
        biClassNamesReaderProvider.overrideWith((ref, key) async => const {'ana': 'Ana Lopes'}),
        fileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
          _files.add(bytes);
          saved.add(fileName);
          return fileName;
        }),
        biExportRepositoryProvider.overrideWithValue(_exports()),
        fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
        typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
          saved.add(fileName);
          return SavedFile(fileName);
        }),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => BiExportActions(
              workspaceId: ref.watch(currentWorkspaceProvider).value?.id ?? '',
              openId: null,
              query: BiQueryContext.parse({'grain': 'week', 'at': period, 'by': ?by}),
              modules: _cards,
              cards: [for (final m in _cards) (module: m, filter: filter, unapplied: false, refused: false)],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  for (final key in [if (preview) ...['bi-export-report', 'bi-export-take']]) {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }
  return (ProviderScope.containerOf(tester.element(find.byType(BiExportActions))), saved);
}

void main() {
  setUpAll(initializeDateFormatting);

  test("a teacher's week holds the numbers of the page's row, in the data, the workbook and on paper", () async {
    final window = biInterval(_week);
    final page = await _read('ws', from: window.from, to: window.to,
        query: const SessionKpiQuery(cut: SessionKpiDimension.practitioner));
    final row = page.parts.singleWhere((p) => p.key == 'ana').figures;
    final s = await _snapshot('ana', BiExportFormat.csv);
    final rows = _csvRows(s);
    for (final (i, id) in heldKpiIds.indexed) {
      final shown = sessionMeasure(page, row, id);
      expect(s.visuals[i].figures.single.value, shown.value(kpiDefinitionOf(id)!.aggregation), reason: id);
      expect(rows[i]['numerator'], '${shown.numerator}', reason: id);
      expect(rows[i]['scope'], 'Teacher = Teacher ana');
      expect(rows[i]['period_name'], 'Week 27, 2026 (Jun 29 – Jul 5)');
      expect((rows[i]['from'], rows[i]['to']), ('2026-06-29', '2026-07-05'));
    }
    expect(rows.first['numerator'], '18');
    expect(rows.first['denominator'], '24');
    final book = _workbookText(biExportWorkbook(await _snapshot('ana', BiExportFormat.xlsx), _words.formats.metricTitle, words: _words));
    expect(book, allOf(contains('Teacher = Teacher ana'), contains('<v>18</v>'), contains('<v>24</v>'), contains('Week 27, 2026')));
    final first = biPrintDocument(s, _words).sections.single.blocks.first as BiPrintFigure;
    expect((first.title, first.value), ('How full the classes were · Teacher = Teacher ana', '75.0%'));
  });

  test('a withheld and an absent figure have no number in any format, only the words a reader may read', () async {
    const empty = BiPeriod(BiGrain.week, 2026, 20);
    for (final (teacher, period, words) in [('dan', _week, _few), ('ana', empty, 'No class was held in this period')]) {
      final s = await _snapshot(teacher, BiExportFormat.csv, period: period);
      expect(s.partial, isTrue);
      for (final row in _csvRows(s)) {
        expect((row['value'], row['numerator'], row['denominator'], row['status']), ('', '', '', 'none'));
        expect(row['note'], startsWith(words));
        expect(row['scope'], 'Teacher = as chosen in the report');
      }
      for (final block in biPrintDocument(s, _words).sections.single.blocks.cast<BiPrintFigure>()) {
        expect(block.value, '—');
        expect(block.note, contains(words));
      }
      final book = _workbookText(biExportWorkbook(await _snapshot(teacher, BiExportFormat.xlsx, period: period), _words.formats.metricTitle, words: _words));
      expect(book, contains(words));
      expect(book, isNot(contains('group_too_small')));
    }
  });

  test('the export asks for the right to it, to the classes, and to people for one teacher', () {
    final all = WorkspacePermission.values.toSet();
    const teacher = [(metricId: fillRateKpiId, filter: BiReportFilter('practitioner', 'eq', 'ana'))];
    const whole = [(metricId: fillRateKpiId, filter: null)];
    expect(biMayExport(teacher, all), isTrue);
    for (final gone in [WorkspacePermission.viewPersonalData, WorkspacePermission.viewRoster, WorkspacePermission.exportData]) {
      expect(biMayExport(teacher, {...all}..remove(gone)), isFalse, reason: gone.name);
    }
    expect(biMayExport(whole, {...all}..remove(WorkspacePermission.viewPersonalData)), isTrue);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at $width the preview names the week, says the grouping is not in it, and saves', (tester) async {
      final (_, saved) = await _open(tester, width: width);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Week 27, 2026 (Jun 29 – Jul 5)', findRichText: true), findsWidgets);
      expect(find.textContaining('the grouping by “Service”'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bi-export-save')));
      await tester.pumpAndSettle();
      expect(saved.single, contains('-analytics-week-27-2026-jun-29-jul-5-'));
    });
  }

  testWidgets("the page's own PDF holds the five cards of a week, none left out, and is named by it", (tester) async {
    final (_, saved) = await _open(tester, preview: false);
    final text = await _pagePdf(tester);
    expect(saved.single, endsWith('-analytics-week-27-2026-jun-29-jul-5.pdf'));
    for (var left = 1; left <= 5; left++) {
      expect(find.text(AppLocalizationsEn().biCardsUnavailable(left)), findsNothing);
    }
    // 29 of 48 places, 25 of 29 came, 4 did not, none called it off late
    for (final (title, value) in [
      ('How full the classes were', '60.4%'),
      ('Who came', '86.2%'),
      (AppLocalizationsEn().biSessionsNoShows, '4'),
      (AppLocalizationsEn().biSessionsLate, '0'),
      (AppLocalizationsEn().biSessionsWaiting, '8'),
    ]) {
      expect(text, contains('$title Week 27, 2026 (Jun 29 – Jul 5) $value'));
    }
    expect(text, contains('29 of 48 places taken'));
    const without = 'Not in this export: the grouping by “Service”. It holds the totals only.';
    expect(without.allMatches(text), hasLength(5), reason: 'each card says it');
  });

  testWidgets("narrowed to a teacher, the page's own PDF names the teacher and holds only their numbers", (tester) async {
    await _open(tester, preview: false, by: null, filter: (by: 'practitioner', value: 'ana'));
    final text = await _pagePdf(tester);
    expect(text, contains('How full the classes were · Teacher: Ana Lopes Week 27, 2026 (Jun 29 – Jul 5) 75.0%'));
    expect('Teacher: Ana Lopes'.allMatches(text), hasLength(5));
    expect(text, contains('18 of 24 places taken'));
    expect(text, contains(RegExp(r'Week 26, 2026 \([^)]*\) — 58\.3%')), reason: 'the week before is hers too: 7 of 12');
    expect(text, isNot(contains('grouping by')));
  });

  testWidgets("what is withheld and what is absent stand in the page's own PDF as words", (tester) async {
    await _open(tester, preview: false, by: null, filter: (by: 'practitioner', value: 'dan'));
    final few = await _pagePdf(tester);
    expect(few, contains('How full the classes were · Teacher: as chosen in the report Week 27, 2026 (Jun 29 – Jul 5) —'));
    expect(_few.allMatches(few), hasLength(5), reason: 'each card says it');
    expect(few, isNot(matches(RegExp(r'\bdan\b'))));
    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, preview: false, by: null, period: '2026-W20');
    final none = await _pagePdf(tester);
    expect(none, contains(RegExp(r'How full the classes were Week 20, 2026 \([^)]*\) —')));
    expect(none, contains('No class was held in this period'));
  });

  testWidgets('the evolution of a filtered card holds the numbers of the filter, week by week', (tester) async {
    final (container, _) = await _open(tester, preview: false);
    Future<Map<int, num?>> weeks(BiFigureFilter? filter) async {
      final read = biModuleSeriesProvider('ws-1', fillRateKpiId, _week, 3, filter);
      final kept = container.listen(read, (_, _) {});
      await tester.pumpAndSettle();
      final series = kept.read().requireValue;
      kept.close();
      return {for (final p in series.points) p.period.index: p.value};
    }

    expect(await weeks(null), {25: null, 26: 16 / 24, 27: 29 / 48});
    expect(await weeks((by: 'practitioner', value: 'ana')), {25: null, 26: 7 / 12, 27: 18 / 24});
  });

  for (final gone in [WorkspacePermission.viewRoster, WorkspacePermission.exportData]) {
    testWidgets('${gone.name} taken away after the preview: nothing is written, and nothing is read again', (tester) async {
      final (container, saved) = await _open(tester);
      container.read(_rights.notifier).take(gone);
      await tester.pump();
      for (final key in ['bi-export-save', 'bi-export-take']) {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        expect(find.text(AppLocalizationsEn().biExportFailedForbidden), findsOneWidget);
        expect(find.byKey(const ValueKey('bi-print-preview')), findsNothing);
      }
      expect(saved, isEmpty);
    });
  }
}
