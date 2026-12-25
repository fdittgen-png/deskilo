// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The five figures of the classes held as cards of the analysis: one read for all five, a cut in its own order and
// words, teachers only for who may see people, and what is said when there is nothing to show.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_session_kpi.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_rules.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_toolbar.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _five = [fillRateKpiId, attendanceKpiId, noShowsKpiId, lateCancellationsKpiId, waitingLengthKpiId];
const _roster = {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster};
final _now = DateTime.utc(2026, 7, 10, 12);

/// A class on [day] July 2026 at [hour] UTC, all of it marked but [open].
DemoCountedClass _held(int day, int hour, int offered, int came, {int missed = 0, int late = 0, int open = 0,
    String room = 'Blue room', List<String> teachers = const ['ana']}) => DemoCountedClass(
  service: (id: 'yoga', name: 'Yoga'),
  room: room,
  startsAt: DateTime.utc(2026, 7, day, hour),
  endsAt: DateTime.utc(2026, 7, day, hour + 1),
  teachers: [for (final t in teachers) (id: t, name: 'Teacher $t')],
  offered: offered,
  came: came,
  notCome: missed,
  attendanceOpen: open,
  cancelledLate: late,
  waiting: 0,
  people: {for (var i = 0; i < came; i++) '${teachers.join()}$i'},
);

/// Week 27: 52 offered, 39 taken, 36 came, 2 did not, 1 late.
final _week = [
  _held(1, 9, 12, 9, missed: 1),
  _held(1, 18, 10, 8, missed: 1, teachers: const ['ana', 'ben']),
  _held(2, 9, 10, 8, late: 1, room: ''),
  _held(3, 9, 10, 6, teachers: const ['cho']),
  _held(4, 10, 10, 5, teachers: const ['cho']),
];

/// Answers what is asked of [classes] and counts the reads; fails while [down].
class _Batch implements KpiBatchReader {
  _Batch(this.classes);

  List<DemoCountedClass> classes;
  final asked = <List<BiBatchRequest>>[];
  bool down = false;

  /// Holds every answer back until it completes.
  Completer<void>? gate;

  @override
  Future<List<BiBatchEntry>> read(String workspaceId, List<BiBatchRequest> requests) async {
    asked.add(requests);
    await gate?.future;
    return [
      for (final r in requests)
        if (down)
          BiBatchEntry.failed(r.key, message: 'down')
        else
          BiBatchEntry.windowed(
            r.key,
            demoSessionsHeld(classes, from: r.from!, to: r.to!, query: r.sessions!, now: _now, timezone: 'UTC'),
          ),
    ];
  }
}

/// Shows the cards [ids] for [query] to a reader with [rights].
Future<_Batch> _pump(
  WidgetTester tester, {
  List<String> ids = const [fillRateKpiId],
  Map<String, String> query = const {'grain': 'week', 'at': '2026-W27'},
  Set<WorkspacePermission> rights = _roster,
  List<DemoCountedClass>? classes,
  double width = 768,
  bool down = false,
}) async {
  tester.view
    ..physicalSize = Size(width, 4000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final batch = _Batch(classes ?? _week)..down = down;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(clock: FixedClock(_now)),
        biBatchReaderProvider.overrideWithValue(batch),
        myPermissionsProvider.overrideWithValue(rights),
        // fixed from the first frame: a feature that loads later asks every figure again, as it should
        enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.workspaceOverview, WorkspaceFeature.sessions}),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                for (final id in ids)
                  BiModuleSection(module: biModules.firstWhere((m) => m.id == id), query: BiQueryContext.parse(query)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return batch;
}

/// The value under [key] of the card.
String _text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the reference week at ${width.toInt()} px: 75.0 % of 52 places', (tester) async {
      await _pump(tester, width: width);
      expect(_text(tester, 'bi-value'), '75.0%');
      expect(find.text('39 of 52 places taken'), findsOneWidget);
      expect(find.textContaining('Week 27, 2026'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the five cards share one read of the period and one of the evolution', (tester) async {
    final batch = await _pump(tester, ids: _five);
    expect([for (final t in tester.widgetList<Text>(find.byKey(const ValueKey('bi-value')))) t.data], [
      '75.0%', '94.7%', '2', '1', '0', //
    ]);
    expect(batch.asked, hasLength(2));
    expect(batch.asked.map((r) => r.length).toSet(), {1, biSeriesWeeks});
  });

  testWidgets('days stand in their own order by their names, and the parts add up', (tester) async {
    final batch = await _pump(
      tester,
      query: const {'grain': 'week', 'at': '2026-W27', 'by': 'weekday', 'view': 'table'},
    );
    final days = [for (final d in ['Wednesday', 'Thursday', 'Friday', 'Saturday']) tester.getTopLeft(find.text(d)).dy];
    expect(days, [...days]..sort());
    expect(_text(tester, 'bi-table-3'), '86.4%'); // 19 of 22
    expect(_text(tester, 'bi-table-total'), '75.0%');
    expect(batch.asked, hasLength(1), reason: 'one cut is one question');
  });

  testWidgets('a class in no room is named so', (tester) async {
    await _pump(tester, query: const {'grain': 'week', 'at': '2026-W27', 'by': 'room', 'view': 'table'});
    expect(find.text('No room'), findsOneWidget);
    expect(find.text('Blue room'), findsOneWidget);
  });

  testWidgets('the parts stand on the dashboard too', (tester) async {
    await _pump(tester, query: const {'grain': 'week', 'at': '2026-W27', 'by': 'service'});
    expect(find.text('Yoga'), findsOneWidget);
  });

  group('by teacher', () {
    const query = {'grain': 'week', 'at': '2026-W27', 'by': 'practitioner', 'view': 'table'};

    testWidgets('without the right to people the address is refused in words, and nothing is asked', (tester) async {
      final batch = await _pump(tester, query: query);
      expect(find.byKey(const ValueKey('bi-forbidden')), findsOneWidget);
      expect(find.byKey(const ValueKey('bi-value')), findsNothing);
      expect(batch.asked, isEmpty);
    });

    testWidgets('small groups are one row with its words, and a class given by two is said', (tester) async {
      await _pump(
        tester,
        query: query,
        rights: {..._roster, WorkspacePermission.viewPersonalData},
        classes: [
          ..._week.take(2),
          _held(3, 9, 10, 3, teachers: const ['dia']),
          _held(4, 9, 10, 4, teachers: const ['eve']),
        ],
      );
      expect(find.text('Teacher ana'), findsOneWidget);
      expect(find.textContaining('Teacher dia'), findsNothing);
      expect(find.text('Others'), findsOneWidget);
      expect(_text(tester, 'bi-table-others'), '35.0%'); // 7 of 20
      expect(find.text('Figures of a few customers are not shown one by one.'), findsOneWidget);
      expect(find.textContaining('given by two teachers'), findsOneWidget);
    });

    testWidgets('the toolbar offers the cut only to who may see people', (tester) async {
      Future<void> open({required bool people}) async {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(people),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: BiToolbar(
                query: BiQueryContext.standard,
                modules: [biModules.firstWhere((m) => m.id == fillRateKpiId)],
                today: DateTime(2026, 7, 10),
                showsPeople: people,
                onChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('bi-group')));
        await tester.pumpAndSettle();
      }

      await open(people: false);
      expect(find.text('Day of the week'), findsWidgets);
      expect(find.text('Teacher'), findsNothing);
      await open(people: true);
      expect(find.text('Teacher'), findsWidgets);
    });
  });

  testWidgets('nothing offered shows no percentage and says why', (tester) async {
    await _pump(tester, ids: const [fillRateKpiId, noShowsKpiId], classes: const []);
    expect([for (final t in tester.widgetList<Text>(find.byKey(const ValueKey('bi-value')))) t.data], ['—', '—']);
    expect(find.textContaining('No class was held in this period'), findsNWidgets(2));
  });

  testWidgets('attendance that is not marked everywhere is said beside the figures it changes', (tester) async {
    await _pump(tester, ids: const [fillRateKpiId, attendanceKpiId], classes: [..._week, _held(5, 9, 10, 0, open: 4)]);
    expect(find.text('Attendance is not marked everywhere.'), findsOneWidget);
  });

  testWidgets('a read that fails says so, and Try again brings the figure', (tester) async {
    final batch = await _pump(tester, down: true);
    expect(find.byKey(const ValueKey('bi-unavailable')), findsOneWidget);
    batch.down = false;
    await tester.tap(find.byKey(const ValueKey('bi-retry')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'bi-value'), '75.0%');
  });

  testWidgets('each press of refresh asks the server once for the figures of the five cards and once for their evolution', (tester) async {
    final batch = await _pump(tester, ids: _five);
    final before = batch.asked.length;
    for (final (press, card) in [0, 0, 3].indexed) {
      // a customer more on Friday's class than at the press before
      batch.classes = [..._week.take(3), _held(3, 9, 10, 7 + press, teachers: const ['cho']), _week.last];
      await tester.tap(find.byKey(const ValueKey('bi-refresh')).at(card));
      await tester.pumpAndSettle();
      expect(batch.asked, hasLength(before + 2 * (press + 1)), reason: 'press ${press + 1}');
      expect(
        [for (final asked in batch.asked.skip(before + 2 * press)) asked.length]..sort(),
        [1, greaterThan(1)],
        reason: 'the figure and its evolution, so that the last point of the line is the figure',
      );
      expect(find.text('${40 + press} of 52 places taken'), findsOneWidget);
    }
  });

  testWidgets('cards asked again together share one question', (tester) async {
    final batch = await _pump(tester, ids: _five);
    final before = batch.asked.length;
    ProviderScope.containerOf(tester.element(find.byType(BiModuleSection).first)).invalidate(biModuleResultProvider);
    await tester.pumpAndSettle();
    expect(batch.asked, hasLength(before + 1));
  });

  testWidgets('a second press while the answer is on its way asks nothing more', (tester) async {
    final batch = await _pump(tester, ids: _five);
    final before = batch.asked.length;
    final gate = batch.gate = Completer<void>();
    for (var press = 0; press < 2; press++) {
      await tester.tap(find.byKey(const ValueKey('bi-refresh')).first);
      await tester.pump();
    }
    expect(batch.asked, hasLength(before + 2), reason: 'the figure and its evolution');
    gate.complete();
    await tester.pumpAndSettle();
    expect(batch.asked, hasLength(before + 2));
    expect(find.byKey(const ValueKey('bi-value')), findsNWidgets(5));
  });

  testWidgets('week 53 has no same week a year earlier, and the card says so', (tester) async {
    await _pump(tester, query: const {'grain': 'week', 'at': '2026-W53', 'cmp': 'year'}, classes: const []);
    expect(find.byKey(const ValueKey('bi-no-same-week')), findsOneWidget);
  });

  test('the cards ask for the rights and features of the server, and reports keep the cut they can carry', () {
    for (final id in _five) {
      final m = biModules.firstWhere((m) => m.id == id);
      expect(m.permissions, _roster);
      expect(m.grains, BiGrain.values.toSet());
      expect(m.groupings, {for (final d in SessionKpiDimension.values) d.name});
      expect(biDimensionsOf(m), isEmpty);
    }
  });
}
