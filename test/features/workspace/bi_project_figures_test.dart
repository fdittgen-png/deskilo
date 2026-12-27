// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The group "Projects" of the analysis page: what a person reads of the hours and of the margin, where a line leads, what
// one without the right to the margin sees, and how refused, failed, empty and loading differ.
import 'dart:async';

import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/loading_view.dart';
import 'package:deskilo/features/projects/domain/project_work_filter.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_projects.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/bi_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import 'project_kpi_answers.dart';

/// The server's two answers, and how often each was asked for.
class _Projects implements ProjectKpiRepository {
  _Projects({this.onHours, this.onMargin});

  final Future<ProjectHoursKpi> Function()? onHours;
  final Future<ProjectMarginKpi> Function()? onMargin;
  int hoursAsked = 0, marginAsked = 0;

  @override
  Future<ProjectHoursKpi> hours(String workspaceId, {required String fromMonth, required String toMonth}) async {
    hoursAsked++;
    return await onHours?.call() ?? projectHoursFromJson(projectHoursAnswer());
  }

  @override
  Future<ProjectMarginKpi> margin(String workspaceId, {required String fromMonth, required String toMonth}) async {
    marginAsked++;
    return await onMargin?.call() ?? projectMarginFromJson(projectMarginAnswer());
  }
}

const _hoursOnly = {WorkspacePermission.viewAnalytics, WorkspacePermission.issueInvoices};
const _all = {..._hoursOnly, WorkspacePermission.viewFinances, WorkspacePermission.managePurchases};
const _phone = 390.0, _desk = 1440.0;

/// The page over March 2025 for a person with [rights], [width] wide; answers the addresses its lines led to.
Future<List<Uri>> _open(
  WidgetTester tester,
  _Projects server, {
  double width = _desk,
  Set<WorkspacePermission> rights = _all,
  String language = 'en',
  bool settle = true,
}) async {
  tester.view.physicalSize = Size(width, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final led = <Uri>[];
  Widget remember(BuildContext context, GoRouterState state) {
    if (!led.contains(state.uri)) led.add(state.uri);
    return const SizedBox();
  }

  const march = BiQueryContext(
    period: BiPeriodRef.fixed(BiPeriod(BiGrain.month, 2025, 3)),
    cards: [projectHoursKpiId, projectMarginKpiId],
  );
  final router = GoRouter(
    initialLocation: Uri(path: '/bi', queryParameters: march.toQuery()).toString(),
    routes: [
      GoRoute(path: '/bi', builder: (_, _) => const BiScreen()),
      GoRoute(path: '/money/projects', builder: remember),
      GoRoute(path: '/money/projects/:id', builder: remember),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(clock: FixedClock(DateTime(2025, 4, 2, 12)), projectKpis: server),
        myPermissionsProvider.overrideWithValue(rights),
        enabledFeaturesSyncProvider.overrideWithValue(const {
          WorkspaceFeature.workspaceOverview,
          WorkspaceFeature.standaloneInvoicing,
        }),
        memberNamesProvider.overrideWith((ref) async => const {'m-ada': 'Ada Lindner'}),
      ],
      child: MaterialApp.router(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }
  return led;
}

/// What stands on the card of the figure [id].
Finder _on(String id, Finder what) => find.descendant(of: find.byKey(ValueKey('bi-module-$id')), matching: what);

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  test('both figures stand only while the projects are on, each for its own rights', () {
    const on = {WorkspaceFeature.workspaceOverview, WorkspaceFeature.standaloneInvoicing};
    List<String> shown(Set<WorkspaceFeature> features, Set<WorkspacePermission> rights) => [
      for (final m in visibleBiModules(features, rights))
        if (m.area == BiArea.projects) m.id,
    ];
    expect(shown(on, _all), [projectHoursKpiId, projectMarginKpiId]);
    expect(shown(on, _hoursOnly), [projectHoursKpiId]);
    expect(shown(on, _all.difference({WorkspacePermission.managePurchases})), [projectHoursKpiId]);
    expect(shown(on, _all.difference({WorkspacePermission.issueInvoices})), isEmpty);
    expect(shown({WorkspaceFeature.workspaceOverview}, _all), isEmpty);
    expect(shown({WorkspaceFeature.standaloneInvoicing}, _all), isEmpty, reason: 'the server refuses while the page is off');
  });

  for (final width in [_phone, _desk]) {
    testWidgets('at $width a person reads the hours and the margin, in all and by project', (tester) async {
      await _open(tester, _Projects(), width: width);
      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(_key('bi-area-projects')).data, 'Projects');
      expect(_on(projectHoursKpiId, find.text('26 h 30 min')), findsWidgets);
      expect(_on(projectHoursKpiId, find.text('24 h billable, on 2 projects')), findsOneWidget);
      expect(_on(projectHoursKpiId, find.text('16 h 30 min')), findsWidgets);

      final people = find.descendant(of: _key('bi-project-people'), matching: find.byType(ListTile));
      expect(people, findsNWidgets(3));
      expect(_on(projectHoursKpiId, find.text('Ada Lindner')), findsOneWidget);
      expect(_on(projectHoursKpiId, find.text('Suppliers')), findsOneWidget);
      expect(_on(projectHoursKpiId, find.text('16 h 30 min, of which 16 h billable')), findsOneWidget);

      expect(_on(projectMarginKpiId, find.text('€3,800.00')), findsWidgets);
      expect(_on(projectMarginKpiId, find.text('Sales €5,000.00, cost €1,200.00, before VAT')), findsOneWidget);
      expect(_on(projectMarginKpiId, find.text('Sales €4,000.00, cost €200.00, before VAT')), findsOneWidget);
    });

    testWidgets('at $width a person without the right to the margin sees the hours, and no word of a margin', (tester) async {
      final server = _Projects();
      await _open(tester, server, width: width, rights: _hoursOnly);
      expect(_on(projectHoursKpiId, find.text('26 h 30 min')), findsWidgets);
      expect(_key('bi-module-$projectMarginKpiId'), findsNothing);
      expect(find.textContaining(RegExp('margin', caseSensitive: false)), findsNothing);
      expect(server.marginAsked, 0, reason: 'nobody asks for what may not be seen');
    });
  }

  testWidgets('a line of the hours leads to the work of the project in the same months', (tester) async {
    final led = await _open(tester, _Projects());
    await tester.tap(_on(projectHoursKpiId, find.text('Shop relaunch')).first);
    await tester.pumpAndSettle();
    expect(led.single.path, '/money/projects/p-shop');
    expect(led.single.queryParameters['part'], 'work');
    final filter = ProjectWorkFilter.read((key) => led.single.queryParameters[key]);
    expect(filter.period, const ProjectWorkPeriod(from: '2025-03-01', to: '2025-03-31'));
    expect(filter.count, 1);
  });

  testWidgets('a line of the margin leads to the project, the group to the list of projects', (tester) async {
    final led = await _open(tester, _Projects());
    await tester.tap(_key('bi-project-amounts-p-logo'));
    await tester.pumpAndSettle();
    expect(led.single.toString(), '/money/projects/p-logo');
    Navigator.of(tester.element(find.byType(SizedBox).last)).pop();
    await tester.pumpAndSettle();
    await tester.tap(_on(projectHoursKpiId, _key('bi-drill')));
    await tester.pumpAndSettle();
    expect(led.last.toString(), '/money/projects');
  });

  testWidgets('a margin that is not known says so and why, never zero and never blank', (tester) async {
    await _open(
      tester,
      _Projects(onMargin: () async => projectMarginFromJson(projectMarginAnswer(withVat: true, other: 1))),
    );
    const why = 'The margin is not known: 2 costs were typed with VAT and say no amount before VAT';
    expect(tester.widget<Text>(_on(projectMarginKpiId, _key('bi-note'))).data, why);
    expect(_on(projectMarginKpiId, find.text('—')), findsWidgets);
    expect(_on(projectMarginKpiId, find.text('€0.00')), findsNothing);
    expect(
      find.descendant(of: _key('bi-project-amounts-p-logo'), matching: find.textContaining(why)),
      findsOneWidget,
      reason: 'the line of the project says it too',
    );
    expect(find.textContaining('1 document in another currency is not in these figures'), findsWidgets);
  });

  testWidgets('how both are counted is said in words', (tester) async {
    await _open(tester, _Projects());
    final open = _key('bi-how-counted');
    if (open.evaluate().isNotEmpty) await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.textContaining('Hours count by the day of the work', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('Sales count in the month of the invoice, a credit note in its own month', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('An invoice counts whole, also its lines typed by hand', skipOffstage: false), findsOneWidget);
  });

  testWidgets('a month that is not over says that it will still change', (tester) async {
    await _open(tester, _Projects(onHours: () async => projectHoursFromJson(projectHoursAnswer(over: false))));
    expect(
      tester.widget<Text>(_on(projectHoursKpiId, _key('bi-note'))).data,
      'The period is not over: these figures will still change.',
    );
  });

  testWidgets('refused, failed, empty and loading are four different things to read', (tester) async {
    await _open(tester, _Projects(onHours: () async => throw const KpiForbidden()));
    expect(_on(projectHoursKpiId, _key('bi-forbidden')), findsOneWidget);
    expect(_on(projectHoursKpiId, _key('bi-unavailable')), findsNothing);
    expect(_on(projectMarginKpiId, find.text('€3,800.00')), findsWidgets, reason: 'the other figure stands');
    await tester.pumpWidget(const SizedBox());

    var fails = true;
    final server = _Projects(
      onHours: () async => fails ? throw const KpiUnavailable('down') : projectHoursFromJson(projectHoursAnswer()),
    );
    await _open(tester, server);
    expect(_on(projectHoursKpiId, _key('bi-unavailable')), findsOneWidget);
    expect(_on(projectHoursKpiId, find.text('0 h')), findsNothing);
    fails = false;
    await tester.tap(_on(projectHoursKpiId, _key('bi-retry')));
    await tester.pumpAndSettle();
    expect(_on(projectHoursKpiId, find.text('26 h 30 min')), findsWidgets, reason: 'asked again, it answers');
    await tester.pumpWidget(const SizedBox());

    await _open(tester, _Projects(onHours: () async => projectHoursFromJson(noProjectHoursAnswer())));
    expect(_on(projectHoursKpiId, find.text('0 h')), findsWidgets);
    expect(
      tester.widget<Text>(_on(projectHoursKpiId, _key('bi-note'))).data,
      'No hours were recorded on projects in this period.',
    );
    expect(_key('bi-project-people'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    final never = Completer<ProjectHoursKpi>();
    await _open(tester, _Projects(onHours: () => never.future), settle: false);
    expect(_on(projectHoursKpiId, find.byType(LoadingView)), findsOneWidget);
    never.complete(projectHoursFromJson(projectHoursAnswer()));
    await tester.pumpAndSettle();
    expect(_on(projectHoursKpiId, find.byType(LoadingView)), findsNothing);
  });

  testWidgets('in German on a phone every word is German', (tester) async {
    await _open(
      tester,
      _Projects(onMargin: () async => projectMarginFromJson(projectMarginAnswer(withVat: true))),
      width: _phone,
      language: 'de',
    );
    expect(tester.takeException(), isNull);
    expect(tester.widget<Text>(_key('bi-area-projects')).data, 'Projekte');
    expect(_on(projectHoursKpiId, find.text('24 h abrechenbar, auf 2 Projekten')), findsOneWidget);
    expect(_on(projectHoursKpiId, find.text('Lieferanten')), findsOneWidget);
    expect(_on(projectMarginKpiId, find.text('Marge der Projekte')), findsOneWidget);
    expect(_on(projectMarginKpiId, find.textContaining('Die Marge ist nicht bekannt: 2 Kosteneinträge')), findsWidgets);
  });
}
