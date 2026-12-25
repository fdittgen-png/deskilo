// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A report on the classes narrowed to one teacher, from the designer to the file: chosen by name, saved, shown on the page
// and exported with the same numbers. Without the right to people the figure is refused in words and the rest stays; a
// teacher who left keeps the filter; several filters on the classes have no one number.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/core/demo/data/demo_bi_export_repository.dart';
import 'package:deskilo/core/demo/data/demo_session_kpi.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/navigation/navigation_style.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/data/fan_out_batch_reader.dart';
import 'package:deskilo/features/workspace/domain/bi_class_scope.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_definition.dart';
import 'package:deskilo/features/workspace/domain/bi_saved_view.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/bi_class_names.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workbook_export_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/unavailable_kpi_repository.dart';

final _now = DateTime.utc(2026, 7, 10, 12);
const _gone = 'as chosen in the report';

/// A class on [month]-[day] with [came] customers of its own, given by [teacher].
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

final _classes = [_held(6, 29, 9, 'ana'), _held(7, 5, 7, 'ana'), _held(7, 2, 8, 'cho'), _held(7, 8, 12, 'ana')];

/// Every question asked, in order.
final _asked = <SessionKpiQuery>[];

Future<SessionsHeldKpi> _read(String _, {required DateTime from, required DateTime to, required SessionKpiQuery query}) async {
  _asked.add(query);
  return demoSessionsHeld(_classes, from: from, to: to, query: query, now: _now, timezone: 'UTC');
}

/// No amount is asked here.
class _NoFinance extends Fake implements FinanceKpiRepository {}

/// One page with the five cards for the month, narrowed by [filters]; the first card by [first] as well.
BiReportDefinition _report({List<BiReportFilter> filters = const [], List<BiReportFilter> first = const []}) => BiReportDefinition(
  period: const BiReportPeriod.relative(BiGrain.month, 0),
  filters: filters,
  pages: [
    BiReportPage(
      id: 'p1',
      title: 'Classes',
      visuals: [
        for (final (i, id) in heldKpiIds.indexed)
          BiReportVisual.kpi(id: 'v$i', metricId: id, layout: BiVisualLayout(order: i)).withFilters(i == 0 ? first : const []),
      ],
    ),
  ],
);

const _ana = BiReportFilter('practitioner', 'eq', 'ana');

/// Saves [report], opens the app and then the report in the designer; the bytes of saved files land in [saved].
Future<(InMemoryBiViewRepository, String, List<List<int>>)> _open(
  WidgetTester tester,
  BiReportDefinition report, {
  Size size = const Size(1440, 3200),
  double textScale = 1,
  Map<String, String> teachers = const {'ana': 'Ana Lopes', 'cho': 'Cho Min'},
  Set<WorkspacePermission> without = const {},
}) async {
  _asked.clear();
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final views = InMemoryBiViewRepository();
  final id = (await views.save(
    'ws-1',
    scope: BiViewScope.private,
    name: 'Week',
    definition: BiViewDefinition.ofReport(report),
    expectedRevision: 0,
  )).id;
  final saved = <List<int>>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {'workspaceOverview': true, 'sessions': true, 'biReportDesigner': true, 'dataExport': true},
          ),
          clock: FixedClock(_now),
          biViews: views,
        ),
        platformIsWebProvider.overrideWithValue(true),
        webShellProvider.overrideWithValue(true),
        if (without.isNotEmpty)
          myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet().difference(without)),
        kpiRepositoryProvider.overrideWithValue(const UnavailableKpiRepository()),
        biBatchReaderProvider.overrideWithValue(const FanOutBatchReader(UnavailableKpiRepository(), null, null, _read)),
        biClassNamesReaderProvider.overrideWith(
          (ref, key) async => switch (key.of) {
            SessionKpiDimension.service => const {'yoga': 'Yoga'},
            SessionKpiDimension.practitioner => teachers,
            _ => const {},
          },
        ),
        biExportRepositoryProvider.overrideWithValue(
          DemoBiExportRepository(
            seats: const UnavailableKpiRepository(),
            finance: _NoFinance(),
            now: () => _now,
            classes: const FanOutBatchReader(UnavailableKpiRepository(), null, null, _read),
          ),
        ),
        fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
        typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
          saved.add(bytes);
          return SavedFile(fileName);
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/bi/report/$id'));
  await tester.pumpAndSettle();
  return (views, id, saved);
}

/// Taps what carries [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)).first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)).first);
  await tester.pumpAndSettle();
}

/// Picks [option] in the field [key].
Future<void> _pick(WidgetTester tester, String key, String option) async {
  await _tap(tester, key);
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// The text of what carries [key].
String _textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key)).first).data!;

void main() {
  test('one filter of the classes is asked, another takes its place, several have no one answer', () {
    const service = BiReportFilter('service', 'eq', 'yoga');
    const level = BiReportFilter('level', 'eq', 'a');
    expect(biClassScopeOf(const [_ana, _ana]).filter?.value, 'ana');
    expect(biClassScopeOf(const [_ana, service]).refused, isTrue);
    expect(biClassScopeOf(const [BiReportFilter('practitioner', 'neq', 'ana')]).refused, isTrue);
    expect(biClassScopeOf(const [level]).unapplied.single.dimension, 'level');
    expect(biReplacesFilter(service, _ana), isTrue);
    expect(biReplacesFilter(service, level), isFalse);
  });

  test("a card stands under the report's, the page's and its own filters", () {
    final shown = [for (final id in heldKpiIds) biModules.firstWhere((m) => m.id == id)];
    final cards = biPageCards(shown, _report(first: const [_ana]));
    expect(cards.first.filter, (by: 'practitioner', value: 'ana'));
    expect(cards.skip(1).every((c) => c.filter == null && !c.refused), isTrue);
    final both = biPageCards(shown, _report(filters: const [BiReportFilter('service', 'eq', 'yoga')], first: const [_ana]));
    expect(both.first.refused, isTrue);
    expect(both.last.filter, (by: 'service', value: 'yoga'));
  });

  testWidgets("a teacher chosen in the designer: the page of the week and its export show the same numbers", (tester) async {
    final (views, id, saved) = await _open(tester, _report());
    await _tap(tester, 'bi-filter-add');
    await _pick(tester, 'bi-class-filter-where', 'whole report');
    await _pick(tester, 'bi-class-filter-by', 'Teacher');
    await _pick(tester, 'bi-class-filter-of-practitioner', 'Ana Lopes');
    await _tap(tester, 'bi-class-filter-apply');
    // July: one of Ana's classes had 7 of 12 places taken, the other 12 of 12
    expect(_textOf(tester, 'bi-visual-value-v0'), '87.5%');
    expect(_textOf(tester, 'bi-scope-v0'), 'Teacher: Ana Lopes');
    await _tap(tester, 'bi-editor-save');
    final report = (await views.list('ws-1')).single.definition!.report!;
    expect(report.filters.single.toJson(), _ana.toJson());

    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(
      Uri(path: '/bi', queryParameters: {'saved': id, 'grain': 'week', 'at': '2026-W27', 'cards': heldKpiIds.join(',')}).toString(),
    );
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('bi-module-$fillRateKpiId'));
    final shown = tester.widget<Text>(find.descendant(of: card, matching: find.byKey(const ValueKey('bi-value')))).data!;
    expect(shown, '75.0%');
    expect(find.descendant(of: card, matching: find.textContaining('18')), findsWidgets);
    expect(find.descendant(of: card, matching: find.text('Teacher: Ana Lopes')), findsOneWidget);
    expect(_asked.skip(1).every((q) => q.filterValue == 'ana' || q.filterValue == null), isTrue);

    await _tap(tester, 'bi-export-report');
    await _tap(tester, 'bi-export-format-csv');
    await _tap(tester, 'bi-export-take');
    expect(find.textContaining(shown, findRichText: true), findsWidgets);
    await _tap(tester, 'bi-export-save');
    final text = utf8.decode(saved.single, allowMalformed: true);
    final line = text.split('\r\n').firstWhere((l) => l.contains(fillRateKpiId) && l.contains('2026-06-29'));
    expect(line, allOf(contains('18'), contains('24'), contains('Teacher = Teacher ana')));
  });

  testWidgets('without the right to people the figure is refused in words, no name is seen, the rest stays', (tester) async {
    await _open(tester, _report(first: const [_ana]), without: {WorkspacePermission.viewPersonalData});
    expect(find.byKey(const ValueKey('bi-visual-forbidden-v0')), findsOneWidget);
    expect(find.textContaining('Ana'), findsNothing);
    expect(_textOf(tester, 'bi-scope-v0'), 'Teacher: $_gone');
    expect(find.byKey(const ValueKey('bi-visual-value-v4')), findsOneWidget);
    expect(_asked.any((q) => q.filterValue == 'ana'), isFalse);
    await _tap(tester, 'bi-filter-add');
    await _tap(tester, 'bi-class-filter-by');
    expect(find.text('Day of the week'), findsWidgets);
    expect(find.text('Teacher'), findsNothing);
  });

  testWidgets('a teacher who left keeps the filter, unnamed, and the figure stays theirs', (tester) async {
    await _open(tester, _report(filters: const [_ana]), teachers: const {'cho': 'Cho Min'});
    expect(find.textContaining(_gone), findsWidgets);
    expect(find.byKey(const ValueKey('bi-filter-report-0')), findsOneWidget);
    expect(_textOf(tester, 'bi-visual-value-v0'), '87.5%');
  });

  testWidgets('two filters on the classes show words and no number', (tester) async {
    await _open(tester, _report(filters: const [BiReportFilter('service', 'eq', 'yoga')], first: const [_ana]));
    expect(find.byKey(const ValueKey('bi-scope-refused-v0')), findsOneWidget);
    expect(find.byKey(const ValueKey('bi-visual-value-v0')), findsNothing);
    expect(find.byKey(const ValueKey('bi-visual-value-v1')), findsOneWidget);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at $width with twice the text a day is chosen by keyboard, and leaving asks', (tester) async {
      await _open(tester, _report(), size: Size(width, 1400), textScale: 2);
      await tester.ensureVisible(find.byKey(const ValueKey('bi-filter-add')));
      await tester.pump();
      Focus.of(tester.element(find.descendant(of: find.byKey(const ValueKey('bi-filter-add')), matching: find.byIcon(Icons.filter_alt_outlined)))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await _tap(tester, 'bi-class-filter-apply');
      expect(find.text('Choose what the filter shows.'), findsOneWidget);
      await _pick(tester, 'bi-class-filter-by', 'Day of the week');
      await _pick(tester, 'bi-class-filter-of-weekday', 'Wednesday');
      await _tap(tester, 'bi-class-filter-apply');
      await tester.drag(find.byKey(const ValueKey('bi-editor-canvas')), const Offset(0, 4000));
      await tester.pump();
      expect(find.byKey(const ValueKey('bi-filter-page-0')), findsOneWidget);
      expect(find.textContaining('Wednesday'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bi-editor-leave')), findsOneWidget);
    });
  }
}
