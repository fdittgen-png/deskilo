// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The analysis of the classes while the app is being filmed: a teacher stands under the invented name of the
// practitioners' own page in the groups, in the title of the rows and in the rows, in the line under a card, on the
// printed page and in every file. The numbers of documents and the amounts stay.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deskilo/app/session_wiring.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_definition.dart';
import 'package:deskilo/features/workspace/domain/bi_report_snapshot.dart';
import 'package:deskilo/features/workspace/domain/bi_saved_view.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/session_kpi_rows.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_export_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_print_preview.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/session_rows_providers.dart';
import 'package:deskilo/features/workspace/providers/workbook_export_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/recording_switch.dart';

const _real = 'Ana Vraie';

/// The teacher is a member of the business: every page of the filmed app names her by the member she is.
const _ana = SessionPractitioner(id: 'p-ana', displayName: _real, memberId: 'm-ana', linkedToMember: true);
final _invented = recordingName('m-ana', _real);
const BiFigureFilter _onlyAna = (by: 'practitioner', value: 'p-ana');

/// The answer to one request as the server writes it, cut into one part that carries the true name.
Map<String, Object?> _answer(BiBatchRequest r) {
  final cut = r.sessions!.cut?.name;
  const amounts = {'invoiced_minor': 71900, 'received_minor': 66000, 'value_minor': 58900};
  final held = {
    'sessions': 3,
    'figures': {
      for (final id in heldKpiIds) id: {'numerator': 39, 'denominator': 52},
    },
  };
  const who = {'key': 'p-ana', 'name': _real};
  return {
    'ok': true,
    'metric_id': r.metricId,
    'metric_version': 1,
    'result': {
      'cut': cut,
      'computed_at': '2026-07-10T12:00:00Z',
      'parts_overlap': false,
      'quality': <String>[],
      'reasons': <String>[],
      if (isSessionSalesKpi(r.metricId))
        'currencies': [
          {
            'currency': 'GBP',
            ...amounts,
            'not_used_minor': 0,
            'not_allocated_minor': 0,
            'parts': [
              if (cut != null) {...who, ...amounts},
            ],
          },
        ]
      else ...{
        'from': '2026-06-29T00:00:00Z',
        'to': '2026-07-06T00:00:00Z',
        ...held,
        'others': null,
        'parts': [
          if (cut != null) {...who, ...held},
        ],
      },
    },
  };
}

/// The figures and the export, from [_answer].
class _Server implements KpiBatchReader, BiExportRepository {
  @override
  Future<List<BiBatchEntry>> read(String workspaceId, List<BiBatchRequest> requests) async => [
    for (final r in requests) biBatchEntryFromJson(r, _answer(r)),
  ];

  @override
  Future<Object?> snapshot(
    String workspaceId, {
    required List<BiBatchRequest> requests,
    required BiExportFormat format,
    String? reportId,
    int? reportRevision,
  }) async => {
    'computed_at': '2026-07-10T12:00:00Z',
    'workspace_id': workspaceId,
    'hash': 'ab12' * 16,
    'format': format.name,
    'results': [
      for (final r in requests) {'request_key': r.key, ..._answer(r)},
    ],
  };
}

/// One class of Ana's behind a figure, one invoice behind an amount.
class _Rows implements SessionRowsRepository {
  /// Whether a second page of classes follows the first.
  bool more = false;

  /// Holds the next page back until it completes.
  Completer<void>? gate;

  @override
  Future<SessionRowsPage> page(
    String workspaceId,
    String metricId, {
    required DateTime from,
    required DateTime to,
    BiFigureFilter? filter,
    Object? after,
  }) async {
    if (after != null) await gate?.future;
    return _page(metricId, last: !more || after != null);
  }

  /// A page with one row; the [last] one names no next.
  SessionRowsPage _page(String metricId, {required bool last}) => sessionRowsFromJson({
    'rows': [
      if (isSessionSalesKpi(metricId))
        {
          'at': '2026-07-01T09:00:00Z',
          'kind': 'pass',
          'amount_minor': 71900,
          'currency': 'GBP',
          'number': 'INV-2026-7',
          'open': false,
          'day_only': false,
          'session_id': null,
          'service': 'Yoga',
        }
      else
        {
          'session_id': 'c1',
          'starts_at': '2026-07-01T09:00:00Z',
          'service': 'Yoga',
          'room': 'Blue room',
          for (final n in ['offered', 'taken', 'came', 'not_come', 'attendance_open', 'late_cancellations', 'waiting'])
            n: 1,
          'teachers': [
            {'id': 'p-ana', 'name': _real},
          ],
          'teachers_withheld': false,
        },
    ],
    'next': last ? null : {'starts_at': '2026-07-01T09:00:00Z', 'id': 'c1'},
    'withheld': false,
  }, metricId);
}

/// The analysis page of the week with its export, filmed from the start or not, over the app's own names.
class _Page {
  _Page(this.tester, {bool filming = true}) : _film = recordingSwitch(start: filming);

  final WidgetTester tester;
  final RecordingOverride _film;
  final rows = _Rows();

  /// How a file leaves the app here.
  FileDeliveryMode delivery = FileDeliveryMode.direct;

  /// The files saved, in order.
  final saved = <Uint8List>[];

  /// Opens the cards of [ids], cut [by] or narrowed to [filter].
  Future<void> open(List<String> ids, {String? by, BiFigureFilter? filter}) async {
    tester.view
      ..physicalSize = const Size(1440, 5000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = _Server();
    // a filter comes from the open report, and an export is of that report
    final views = InMemoryBiViewRepository();
    final opened = filter == null
        ? null
        : await views.save(
            'ws-1',
            scope: BiViewScope.private,
            name: 'One teacher',
            definition: BiViewDefinition.ofReport(
              BiReportDefinition(
                period: const BiReportPeriod.relative(BiGrain.week, 0),
                filters: [BiReportFilter(filter.by, 'eq', filter.value)],
                pages: [
                  BiReportPage(
                    id: 'p1',
                    title: 'Classes',
                    visuals: [
                      for (final (i, id) in ids.indexed)
                        BiReportVisual.kpi(id: 'v$i', metricId: id, layout: BiVisualLayout(order: i)),
                    ],
                  ),
                ],
              ),
            ),
            expectedRevision: 0,
          );
    final query = BiQueryContext.parse({'grain': 'week', 'at': '2026-W27', 'by': ?by});
    final cards = [
      for (final id in ids)
        (module: biModules.firstWhere((m) => m.id == id), filter: filter, unapplied: false, refused: false),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(
            clock: FixedClock(DateTime.utc(2026, 7, 10, 12)),
            biViews: views,
            sessionResources: InMemorySessionResources(
              offered: (_, _) async => true,
              practitioners: const {
                'ws-1': [_ana],
              },
            ),
          ),
          _film.override,
          biTeacherNamesFromApp,
          classFilterNamesFromApp,
          biBatchReaderProvider.overrideWithValue(server),
          biExportRepositoryProvider.overrideWithValue(server),
          sessionRowsRepositoryProvider.overrideWithValue(rows),
          myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
          enabledFeaturesSyncProvider.overrideWithValue(const {
            WorkspaceFeature.workspaceOverview,
            WorkspaceFeature.sessions,
            WorkspaceFeature.pdfExport,
            WorkspaceFeature.dataExport,
          }),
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
                    builder: (context, ref, _) {
                      ref.watch(biViewsProvider('ws-1'));
                      return BiExportActions(
                        workspaceId: ref.watch(currentWorkspaceProvider).value?.id ?? '',
                        openId: opened?.id,
                        query: query.narrowedTo(filter),
                        modules: [for (final c in cards) c.module],
                        cards: cards,
                      );
                    },
                  ),
                  for (final c in cards) BiModuleSection(module: c.module, query: query, card: c),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Begins or ends the filming while the page stands open.
  Future<void> film({required bool on}) async {
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(_film.filming.notifier).turn(on: on);
    await tester.pump();
  }

  /// Lets an answer, a sheet or a notice that is on its way arrive.
  Future<void> settle() => tester.pumpAndSettle();

  /// Presses what carries [key].
  Future<void> tap(String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)).first);
    await tester.tap(find.byKey(ValueKey(key)).first);
    await tester.pumpAndSettle();
  }

  /// Presses [key], and filming begins while the file it asks for is being made.
  Future<void> filmWhileMaking(String key) async {
    await tester.runAsync(() => tester.tap(find.byKey(ValueKey(key))));
    await film(on: true);
  }

  /// Presses [key] and waits for the file it saves.
  Future<Uint8List> file(String key) async {
    final before = saved.length;
    await tester.runAsync(() async {
      await tester.tap(find.byKey(ValueKey(key)));
      await untilReal(() async {
        await tester.pump();
        return saved.length > before;
      }, what: 'the file of $key');
    });
    await tester.pumpAndSettle();
    return saved.last;
  }
}

/// The words of the PDF [bytes].
String _paper(Uint8List bytes) => pdfPageLines(bytes).join(' ').replaceAll(RegExp(r'\s+'), ' ');

/// Expects the invented name on the page and the true one nowhere.
void _onlyInvented({Matcher shown = findsWidgets}) {
  expect(find.textContaining(_real, findRichText: true, skipOffstage: false), findsNothing);
  expect(find.textContaining(_invented, findRichText: true), shown);
}

/// What carries [name] in the preview of an export.
Finder _previewed(String name) => find.descendant(
  of: find.byType(BiPrintPreview),
  matching: find.textContaining(name, findRichText: true),
);

void main() {
  testWidgets('not filmed, the groups, the title and the rows carry the name of the business', (tester) async {
    final page = _Page(tester, filming: false);
    await page.open(const [fillRateKpiId], by: 'practitioner');
    await page.tap('bi-row-open-p-ana');
    expect(tester.widget<Text>(find.byKey(const ValueKey('bi-figure-rows-title'))).data, startsWith(_real));
    expect(find.textContaining('Blue room · $_real'), findsOneWidget);
  });

  for (final id in [fillRateKpiId, sessionsValueKpiId]) {
    testWidgets('filmed, the groups by teacher and the title of the rows of $id are invented', (tester) async {
      final page = _Page(tester);
      await page.open([id], by: 'practitioner');
      _onlyInvented();
      await page.tap('bi-row-open-p-ana');
      expect(tester.widget<Text>(find.byKey(const ValueKey('bi-figure-rows-title'))).data, startsWith(_invented));
      _onlyInvented();
    });
  }

  testWidgets('filmed, a row of the classes names its teacher as invented', (tester) async {
    final page = _Page(tester);
    await page.open(const [attendanceKpiId]);
    await page.tap('bi-session-rows-$attendanceKpiId');
    expect(find.textContaining('Blue room · $_invented'), findsOneWidget);
    _onlyInvented();
  });

  testWidgets("filmed, the number of the business's own document stays", (tester) async {
    final page = _Page(tester);
    await page.open(const [salesInvoicedKpiId]);
    await page.tap('bi-session-rows-$salesInvoicedKpiId');
    expect(find.textContaining('INV-2026-7'), findsOneWidget);
  });

  testWidgets("filmed, the line under a card and the page's own PDF are invented", (tester) async {
    final page = _Page(tester);
    await page.open(const [fillRateKpiId, salesInvoicedKpiId], filter: _onlyAna);
    expect(tester.widget<Text>(find.byKey(const ValueKey('bi-scope-$fillRateKpiId')).first).data, 'Teacher: $_invented');
    _onlyInvented();
    final paper = _paper(await page.file('bi-export-pdf'));
    expect(paper, contains('Teacher: $_invented'));
    expect(paper, isNot(contains(_real)));
  });

  testWidgets('filmed, the preview and every file of an export are invented', (tester) async {
    final page = _Page(tester);
    await page.open(const [fillRateKpiId, salesInvoicedKpiId], filter: _onlyAna);
    await page.tap('bi-export-report');
    for (final format in ['csv', 'xlsx', 'pdf']) {
      await page.tap('bi-export-format-$format');
      await page.tap('bi-export-take');
      _onlyInvented();
      expect(_previewed(_invented), findsWidgets);
      final bytes = await page.file('bi-export-save');
      final text = switch (format) {
        'csv' => utf8.decode(bytes, allowMalformed: true),
        'pdf' => _paper(bytes),
        _ => [
          for (final f in ZipDecoder().decodeBytes(bytes).files)
            if (f.name.endsWith('.xml')) utf8.decode(f.content as List<int>),
        ].join(),
      };
      expect(text, contains(_invented), reason: format);
      expect(text, isNot(contains(_real)), reason: format);
    }
  });

  testWidgets('filming begins while the rows stand open: the true name is gone with the next frame', (tester) async {
    final page = _Page(tester, filming: false);
    await page.open(const [fillRateKpiId], by: 'practitioner');
    await page.tap('bi-row-open-p-ana');
    await page.film(on: true);
    expect(find.textContaining(_real, skipOffstage: false), findsNothing);
    await page.settle();
    _onlyInvented();
    await page.film(on: false);
    await page.settle();
    expect(find.textContaining(_invented), findsNothing);
    expect(find.textContaining('Blue room · $_real'), findsOneWidget);
  });

  testWidgets('filming begins while an export is previewed: the preview is dropped, not shown with the name', (tester) async {
    final page = _Page(tester, filming: false);
    await page.open(const [fillRateKpiId], filter: _onlyAna);
    await page.tap('bi-export-report');
    await page.tap('bi-export-take');
    expect(_previewed(_real), findsWidgets);
    await page.film(on: true);
    await tester.pump();
    expect(find.textContaining(_real, findRichText: true, skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('bi-export-save')), findsNothing);
    await page.tap('bi-export-take');
    _onlyInvented();
    expect(_previewed(_invented), findsWidgets);
  });

  testWidgets('filming begins while the next page is on its way: no true name comes back with it', (tester) async {
    final page = _Page(tester, filming: false);
    page.rows.more = true;
    await page.open(const [attendanceKpiId]);
    await page.tap('bi-session-rows-$attendanceKpiId');
    final gate = page.rows.gate = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('session-rows-more')));
    await tester.pump();
    await page.film(on: true);
    await page.settle();
    gate.complete();
    await page.settle();
    _onlyInvented(shown: findsOneWidget);
    await page.tap('session-rows-more');
    _onlyInvented(shown: findsNWidgets(2));
    expect(find.byKey(const ValueKey('session-rows-more')), findsNothing);
  });

  testWidgets('filming begins while a PDF is being made: it is neither kept nor handed over, the next one is', (tester) async {
    final page = _Page(tester, filming: false);
    await page.open(const [fillRateKpiId], filter: _onlyAna);
    await page.tap('bi-export-report');
    await page.tap('bi-export-format-pdf');
    await page.tap('bi-export-take');
    await page.filmWhileMaking('bi-export-save');
    await page.settle();
    await page.tap('bi-export-take');
    final paper = _paper(await page.file('bi-export-save'));
    expect(page.saved, hasLength(1), reason: 'the file begun before the filming is not handed over');
    expect(paper, contains(_invented));
    expect(paper, isNot(contains(_real)));
  });

  testWidgets('filming begins while a person chooses where a file goes: it goes nowhere', (tester) async {
    final page = _Page(tester, filming: false)..delivery = FileDeliveryMode.exportChooser;
    await page.open(const [fillRateKpiId], filter: _onlyAna);
    await page.tap('bi-export-report');
    await page.tap('bi-export-format-csv');
    await page.tap('bi-export-take');
    await tester.tap(find.byKey(const ValueKey('bi-export-save')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await page.film(on: true);
    await tester.tap(find.byKey(const ValueKey('file-export-keep')));
    await page.settle();
    expect(page.saved, isEmpty);
    expect(find.byKey(const ValueKey('bi-export-take')), findsOneWidget);
  });

  testWidgets("filming begins while the page's own PDF is being made: it is said to be not made, and Try again makes it", (
    tester,
  ) async {
    final page = _Page(tester, filming: false);
    await page.open(const [fillRateKpiId], filter: _onlyAna);
    await page.filmWhileMaking('bi-export-pdf');
    await untilRealAndPumped(
      tester,
      () => page.saved.isNotEmpty || find.text('The PDF could not be made.').evaluate().isNotEmpty,
      what: 'the answer to the press',
    );
    expect(page.saved, isEmpty);
    await page.settle();
    expect(find.text('The PDF could not be made.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bi-export-pdf-retry')));
    await untilRealAndPumped(tester, () => page.saved.isNotEmpty, what: 'the second PDF');
    await page.settle();
    final paper = _paper(page.saved.single);
    expect(paper, contains('Teacher: $_invented'));
    expect(paper, isNot(contains(_real)));
  });
}
