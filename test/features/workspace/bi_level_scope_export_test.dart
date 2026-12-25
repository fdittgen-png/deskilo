// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place figure narrowed to one level says so wherever an export shows it: the preview, the PDF, the CSV and the
// workbook name the level beside the figure. A level nobody can name any more is said without its id.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_definition.dart';
import 'package:deskilo/features/workspace/domain/bi_report_snapshot.dart';
import 'package:deskilo/features/workspace/domain/bi_saved_view.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_export_sheet.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/workbook_export_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/bi_report_fixture.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

const _seats = 'capacity.seat_utilisation';

/// A plan with one level, the first floor.
class _OneLevel extends FakeFloorPlanRepository {
  @override
  Future<List<Level>> fetchLevels(String workspaceId) async =>
      [Level(id: 'l1', workspaceId: workspaceId, name: 'First floor', sortOrder: 0)];
}

/// The server's export read, which answers a level's figure without the level's name; keeps what it was asked.
class _Exports implements BiExportRepository {
  final asked = <BiBatchRequest>[];

  @override
  Future<Object?> snapshot(
    String workspaceId, {
    required List<BiBatchRequest> requests,
    required BiExportFormat format,
    String? reportId,
    int? reportRevision,
  }) async {
    asked.addAll(requests);
    return fixtureAnswerOf(requests, workspaceId: workspaceId, format: format);
  }
}

/// A saved report of one place figure, narrowed to [level] for the [whole] report or for the figure alone.
BiReportDefinition _report(String level, {required bool whole}) => BiReportDefinition(
  period: const BiReportPeriod.fixed(BiGrain.month, '2026-09'),
  filters: [if (whole) BiReportFilter('level', 'eq', level)],
  pages: [
    BiReportPage(
      id: 'p1',
      title: 'Places',
      visuals: [
        BiReportVisual.kpi(id: 'v1', metricId: _seats, layout: const BiVisualLayout(order: 0))
            .withFilters([if (!whole) BiReportFilter('level', 'eq', level)]),
      ],
    ),
  ],
);

/// Takes the export of [report] as [format], reads its preview and saves it: the preview's words, the file, the requests.
Future<(String, Uint8List, List<BiBatchRequest>)> _take(
  WidgetTester tester,
  BiReportDefinition report,
  BiExportFormat format,
) async {
  tester.view
    ..physicalSize = const Size(1000, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final views = InMemoryBiViewRepository();
  final open = await views.save(
    'ws-1',
    scope: BiViewScope.private,
    name: 'Places',
    definition: BiViewDefinition.ofReport(report),
    expectedRevision: 0,
  );
  final exports = _Exports();
  final saved = <Uint8List>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(clock: FixedClock(DateTime.utc(2026, 9, 15, 12)), biViews: views, floorPlan: _OneLevel()),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
        enabledFeaturesSyncProvider.overrideWithValue(const {
          WorkspaceFeature.workspaceOverview,
          WorkspaceFeature.dataExport,
          WorkspaceFeature.pdfExport,
        }),
        biExportRepositoryProvider.overrideWithValue(exports),
        fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
        typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
          saved.add(bytes);
          return SavedFile(fileName);
        }),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              final workspace = ref.watch(currentWorkspaceProvider).value?.id ?? '';
              ref.watch(biViewsProvider(workspace));
              return BiExportActions(
                workspaceId: workspace,
                openId: open.id,
                query: BiQueryContext.parse(const {'grain': 'month', 'at': '2026-09'}),
                modules: [biModules.firstWhere((m) => m.id == _seats)],
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  for (final key in ['bi-export-report', 'bi-export-format-${format.name}', 'bi-export-take']) {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }
  final preview = [
    for (final t in tester.widgetList<RichText>(
      find.descendant(of: find.byKey(const ValueKey('bi-print-preview')), matching: find.byType(RichText)),
    ))
      t.text.toPlainText(),
  ].join('\n');
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('bi-export-save')));
    await untilReal(() async {
      await tester.pump();
      return saved.isNotEmpty;
    }, what: 'the export as ${format.name}');
  });
  await tester.pumpAndSettle();
  return (preview, saved.single, exports.asked);
}

/// The words [bytes] hold as a file of [format].
String _words(Uint8List bytes, BiExportFormat format) => switch (format) {
  BiExportFormat.pdf => pdfPageLines(bytes).join('\n'),
  BiExportFormat.csv => utf8.decode(bytes, allowMalformed: true),
  BiExportFormat.xlsx => [
    for (final f in ZipDecoder().decodeBytes(bytes).files)
      if (f.name.endsWith('.xml')) utf8.decode(f.content as List<int>),
  ].join('\n'),
};

void main() {
  for (final format in BiExportFormat.values) {
    testWidgets('the ${format.name} and its preview name the level beside the figure', (tester) async {
      final (preview, bytes, asked) = await _take(tester, _report('l1', whole: false), format);
      expect(preview, contains('Seat utilisation · Level = First floor'));
      final words = _words(bytes, format);
      if (format == BiExportFormat.csv) {
        final row = words.trimRight().split('\r\n').last;
        expect(row, contains('Level = First floor'));
      }
      expect(words, contains('Level = First floor'));
      expect((asked.single.metricId, asked.single.levelId), (_seats, 'l1'), reason: 'asked as before');
    });
  }

  testWidgets('a level that is gone is said without its id, beside the figure and among the filters', (tester) async {
    final (preview, bytes, _) = await _take(tester, _report('l9', whole: true), BiExportFormat.csv);
    expect(preview, contains('Level = as chosen in the report'));
    final words = _words(bytes, BiExportFormat.csv);
    expect('Level = as chosen in the report'.allMatches(words), hasLength(2));
    expect('$preview$words', isNot(contains('l9')));
  });
}
