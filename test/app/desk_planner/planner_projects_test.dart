// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S3) -- the planner's Projects choice beside the rooms and the practitioners: the address keeps it, the day or
// the week shows the projects' dated work a column a day, each the row a class is, opening its project; undated work
// stays off, and a failed read says so with Try again.
import 'package:deskilo/app/desk_planner/desk_planner.dart';
import 'package:deskilo/app/desk_planner/planner_projects_board.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/calendar/presentation/widgets/calendar_item_row.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../features/projects/projects_fixture.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/desk_calendar.dart';

final _calendar = WorkspaceCalendar(timezone: 'UTC', openWeekdays: const [1, 2, 3, 4, 5], workHours: WorkHours.defaults, closures: const []);

final _day = DateTime(kTestNow.year, kTestNow.month, kTestNow.day);

String _at(DateTime day, int hour) => DateTime.utc(day.year, day.month, day.day, hour).toIso8601String();

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

/// The project 'Website' with a dated time today at 14:00, tomorrow at 09:00, and an undated sale today.
FakeProjectDoor _door() {
  final tomorrow = _day.add(const Duration(days: 1));
  return FakeProjectDoor(
    entries: [
      {...entry('t-1', 'Time', label: 'Draft', atTime: _at(_day, 14)), 'day': _iso(_day)},
      {...entry('t-2', 'Time', label: 'Review', atTime: _at(tomorrow, 9)), 'day': _iso(tomorrow)},
      {...entry('s-1', 'Sale', label: 'Hosting'), 'day': _iso(_day)},
    ],
  );
}

Future<void> _pump(WidgetTester tester, FakeProjectDoor door, List<DateTime> days) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => Scaffold(body: PlannerProjectsBoard(days: days, calendar: _calendar))),
      GoRoute(path: '${Routes.moneyProjects}/:id', builder: (_, s) => Text('project-${s.pathParameters['id']}')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(),
        projectCommandProvider.overrideWithValue(door.call),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices}),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.invoicing, WorkspaceFeature.standaloneInvoicing}),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await settle(tester);
}

void main() {
  test('the address keeps the Projects choice; choosing rooms or practitioners lets go of it', () {
    final a = DeskPlannerAddress.parse({'board': 'sessions', 'day': '2026-12-08', 'cols': 'projects'}, today: DateTime(2026, 12, 5));
    expect(a.projects, isTrue);
    expect(a.location, '/calendar?board=sessions&day=2026-12-08&cols=projects');
    expect(a.copyWith(day: DateTime(2026, 12, 9)).projects, isTrue);
    final rooms = a.copyWith(columns: PlanColumnSource.practitioners, projects: false);
    expect(rooms.projects, isFalse);
    expect(rooms.location, '/calendar?board=sessions&day=2026-12-08&cols=practitioners');
    expect(DeskPlannerAddress.parse({'cols': 'rooms'}, today: DateTime(2026, 12, 5)).projects, isFalse);
  });

  test('the day shows its one day, the week its seven from the week\'s first day', () {
    final a = DeskPlannerAddress.parse({'day': '2026-12-09', 'cols': 'projects'}, today: DateTime(2026, 12, 5));
    final week = plannerShownDays(a, DateTime.monday);
    expect(week, hasLength(7));
    expect(week.first, DateTime(2026, 12, 7));
    expect(plannerShownDays(a.copyWith(view: PlannerView.day), DateTime.monday), [DateTime(2026, 12, 9)]);
  });

  testWidgets('each day is a column of its dated project work, the row a class is, opening its project; undated work '
      'stays off', (tester) async {
    final tomorrow = _day.add(const Duration(days: 1));
    await _pump(tester, _door(), [_day, tomorrow]);

    final today = find.byKey(ValueKey('planner-projects-${_iso(_day)}'));
    final next = find.byKey(ValueKey('planner-projects-${_iso(tomorrow)}'));
    expect(find.descendant(of: today, matching: find.byKey(const ValueKey('calendar-item-project-entry-t-1'))), findsOneWidget);
    expect(find.descendant(of: next, matching: find.byKey(const ValueKey('calendar-item-project-entry-t-2'))), findsOneWidget);
    expect(find.byKey(const ValueKey('calendar-item-project-entry-s-1')), findsNothing, reason: 'a sale with no hour');
    expect(find.byType(CalendarItemRow), findsNWidgets(2));
    expect(tester.getTopLeft(next).dx, greaterThan(tester.getTopLeft(today).dx), reason: 'the days stand side by side');

    await tester.tap(find.byKey(const ValueKey('calendar-item-project-entry-t-1')));
    await settle(tester);
    expect(find.text('project-p-1'), findsOneWidget);
  });

  testWidgets('a failed read says so with Try again; the retry shows the work', (tester) async {
    final door = _door()..failures['list'] = Exception('down');
    await _pump(tester, door, [_day]);
    expect(find.byKey(const ValueKey('inline-banner-action')), findsOneWidget);
    expect(find.byType(CalendarItemRow), findsNothing);

    door.failures.clear();
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await settle(tester);
    expect(find.byKey(const ValueKey('calendar-item-project-entry-t-1')), findsOneWidget);
  });

  testWidgets('in the Demo, Projects stands beside Practitioners in the column choice and shows the projects\' week',
      (tester) async {
    await pumpDeskCalendar(tester, size: const Size(1440, 1000), query: '?board=sessions&day=${demoToday()}');
    final choice = find.byType(SegmentedButton<String>);
    final segments = tester.widget<SegmentedButton<String>>(choice).segments.map((s) => s.value).toList();
    expect(segments, ['rooms', 'practitioners', plannerProjectsColumns]);

    await tester.tap(find.descendant(of: choice, matching: find.text('Projects')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(locationOf(tester), contains('cols=projects'));
    expect(find.byType(PlannerProjectsBoard), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.descendant(of: choice, matching: find.text('Practitioners')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(locationOf(tester), contains('cols=practitioners'));
    expect(find.byType(PlannerProjectsBoard), findsNothing);
  });
}
