// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S2) -- the projects' dated work on the calendar: a recorded time or a task with its hour shows in the
// Projects section of its day, apart from the classes, as the same row a class is, and opens its project's record.
// Undated work and the project itself stay off. The calendar's filters choose it like any kind, it is offered to who
// may see the projects only; on another member's calendar it shows the work that member recorded, and a failed read
// says so without hiding the rest.
import 'package:deskilo/app/projects_calendar.dart';
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/demo/data/calendar_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/calendar/presentation/screens/calendar_hub_screen.dart';
import 'package:deskilo/features/calendar/presentation/widgets/calendar_item_row.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../projects/projects_fixture.dart';

const _phone = Size(390, 1600);
const _desk = Size(1280, 1000);

/// Today's class, at 09:00 UTC.
final _yoga = CalendarItem(
  kind: CalendarKind.session,
  id: 'yoga',
  at: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 9),
  until: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 10),
  memberId: 'member-1',
  title: 'Yoga',
  body: 'Studio 1',
  link: const SessionLink('s-1'),
);

/// Today at [hour] UTC, as the server writes a time.
String _today(int hour) =>
    DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, hour).toIso8601String();

/// A door holding the project 'Website' with a dated time (14:00, 90 minutes) and an undated sale of the same day.
FakeProjectDoor _door() => FakeProjectDoor(
  entries: [
    {...entry('t-1', 'Time', label: 'Draft', atTime: _today(14)), 'day': _today(14).substring(0, 10)},
    {...entry('s-1', 'Sale', label: 'Hosting'), 'day': _today(14).substring(0, 10)},
  ],
);

const _projectRow = ValueKey('calendar-item-project-entry-t-1');
const _undatedRow = ValueKey('calendar-item-project-entry-s-1');
const _classRow = ValueKey('calendar-item-yoga');

Finder get _projectsHeading => find.byWidgetPredicate(
  (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('calendar-projects-'),
);

Future<FakeCalendarRepository> _pump(
  WidgetTester tester,
  FakeProjectDoor door, {
  Size size = _phone,
  Set<WorkspacePermission> permissions = const {WorkspacePermission.issueInvoices},
  FakeWorkspaceRepository? workspace,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calendar = FakeCalendarRepository()..items.add(_yoga);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const CalendarHubScreen(projects: projectsOnCalendar)),
      GoRoute(path: '${Routes.moneyProjects}/:id', builder: (_, s) => Text('project-${s.pathParameters['id']}')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(calendar: calendar, workspace: workspace),
        projectCommandProvider.overrideWithValue(door.call),
        myPermissionsProvider.overrideWithValue(permissions),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.calendarHub,
          WorkspaceFeature.calendarViews,
          WorkspaceFeature.sessions,
          WorkspaceFeature.invoicing,
          WorkspaceFeature.standaloneInvoicing,
        }),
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
  return calendar;
}

Future<void> _toggleKind(WidgetTester tester, CalendarKind kind) async {
  await tester.ensureVisible(find.byKey(const ValueKey('calendar-filters')));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('calendar-filters')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('calendar-kind-${kind.wire}')));
  await tester.pumpAndSettle();
  Navigator.of(tester.element(find.byKey(const ValueKey('calendar-filters-sheet')))).pop();
  await settle(tester);
}

void main() {
  for (final (name, size) in [('phone', _phone), ('desk', _desk)]) {
    testWidgets('on a $name the dated work shows in its own Projects section as a class row does, and opens its '
        'project; undated work does not', (tester) async {
      await _pump(tester, _door(), size: size);

      expect(find.byKey(_classRow), findsOneWidget);
      expect(_projectsHeading, findsOneWidget);
      expect(tester.widget<Text>(_projectsHeading).data, en.projectsMenu);
      expect(find.byKey(_projectRow), findsOneWidget);
      expect(find.byKey(_undatedRow), findsNothing, reason: 'a sale with no hour stays off the calendar');
      expect(find.text('Website'), findsNothing, reason: 'the project itself is no row; only its work names it');

      // The same component as the class, laid out the same way, below the class and the Projects heading.
      final classTile = find.ancestor(of: find.byKey(_classRow), matching: find.byType(CalendarItemRow));
      final projectTile = find.ancestor(of: find.byKey(_projectRow), matching: find.byType(CalendarItemRow));
      expect(classTile, findsOneWidget);
      expect(projectTile, findsOneWidget);
      expect(tester.getSize(projectTile), tester.getSize(classTile));
      expect(tester.getTopLeft(_projectsHeading).dy, greaterThan(tester.getTopLeft(classTile).dy));
      expect(tester.getTopLeft(projectTile).dy, greaterThan(tester.getTopLeft(_projectsHeading).dy));
      expect(find.descendant(of: find.byKey(_projectRow), matching: find.text('Draft · Website')), findsOneWidget);
      expect(find.descendant(of: find.byKey(_projectRow), matching: find.byIcon(Icons.chevron_right)), findsOneWidget);

      await tester.tap(find.byKey(_projectRow));
      await settle(tester);
      expect(find.text('project-p-1'), findsOneWidget);
    });
  }

  testWidgets('the filters choose the projects like any kind, and the server is never asked for them',
      (tester) async {
    final calendar = await _pump(tester, _door());

    await _toggleKind(tester, CalendarKind.session);
    expect(find.byKey(_classRow), findsOneWidget);
    expect(find.byKey(_projectRow), findsNothing, reason: 'classes alone leave the projects out');
    expect(_projectsHeading, findsNothing);

    await _toggleKind(tester, CalendarKind.project);
    expect(find.byKey(_projectRow), findsOneWidget);
    expect(calendar.queries.last.kinds, {CalendarKind.session});

    await _toggleKind(tester, CalendarKind.session);
    expect(find.byKey(_projectRow), findsOneWidget);
    expect(find.byKey(_classRow), findsNothing);
    expect(calendar.queries.last.kinds, isEmpty, reason: 'the projects alone ask the server for nothing');
  });

  testWidgets('the Projects chip stands directly beside the Classes chip in the filters', (tester) async {
    await _pump(tester, _door());
    await tester.ensureVisible(find.byKey(const ValueKey('calendar-filters')));
    await tester.tap(find.byKey(const ValueKey('calendar-filters')));
    await tester.pumpAndSettle();
    final chips = find.descendant(of: find.byKey(const ValueKey('calendar-filters-sheet')), matching: find.byType(FilterChip));
    final keys = [for (final chip in tester.widgetList<FilterChip>(chips)) (chip.key! as ValueKey<String>).value];
    expect(keys[keys.indexOf('calendar-kind-session') + 1], 'calendar-kind-project');
  });

  testWidgets('on another member\'s calendar the section shows the work that member recorded, planned or spent, and '
      'none of anybody else\'s', (tester) async {
    final door = FakeProjectDoor(
      entries: [
        {...entry('t-1', 'Time', label: 'Draft', atTime: _today(14)), 'day': _today(14).substring(0, 10), 'created_by_user': 'user-1'},
        {...entry('e-2', 'Event', label: 'Kick-off', atTime: _today(11), sell: null), 'day': _today(11).substring(0, 10), 'created_by_user': 'user-2'},
        {...entry('t-3', 'Time', label: 'Fixes', atTime: _today(16)), 'day': _today(16).substring(0, 10), 'created_by_user': 'user-2'},
      ],
    );
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
      ..otherMembers.add(
        const Member(id: 'member-2', workspaceId: 'ws-1', userId: 'user-2', isAdmin: false, isOwner: false, status: MemberStatus.active),
      );
    await _pump(tester, door,
        workspace: workspace, permissions: const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances});
    expect(find.byKey(_projectRow), findsOneWidget, reason: 'the own calendar shows all the dated work');

    await tester.ensureVisible(find.byKey(const ValueKey('calendar-member-chip')));
    await tester.tap(find.byKey(const ValueKey('calendar-member-chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-member-member-2')));
    await settle(tester);

    expect(_projectsHeading, findsOneWidget);
    expect(find.byKey(const ValueKey('calendar-item-project-entry-e-2')), findsOneWidget, reason: 'her planned work');
    expect(find.byKey(const ValueKey('calendar-item-project-entry-t-3')), findsOneWidget, reason: 'her recorded time');
    expect(find.byKey(_projectRow), findsNothing, reason: 'recorded by somebody else');
  });

  testWidgets('who may not see the projects has neither the section nor its filter', (tester) async {
    final door = _door();
    await _pump(tester, door, permissions: const {});

    expect(find.byKey(_classRow), findsOneWidget);
    expect(find.byKey(_projectRow), findsNothing);
    expect(_projectsHeading, findsNothing);
    expect(door.callsOf('list'), isEmpty, reason: 'the projects are not even read');
    await tester.ensureVisible(find.byKey(const ValueKey('calendar-filters')));
    await tester.tap(find.byKey(const ValueKey('calendar-filters')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-kind-project')), findsNothing);
    expect(find.byKey(const ValueKey('calendar-kind-session')), findsOneWidget);
  });

  testWidgets('a failed read of the projects says so with Try again and keeps the classes; the retry shows the work',
      (tester) async {
    final door = _door()..failures['list'] = Exception('down');
    await _pump(tester, door);

    expect(find.byKey(_classRow), findsOneWidget);
    expect(find.byKey(_projectRow), findsNothing);
    expect(find.byKey(const ValueKey('inline-banner-action')), findsOneWidget);

    door.failures.clear();
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await settle(tester);
    expect(find.byKey(const ValueKey('inline-banner-action')), findsNothing);
    expect(find.byKey(_projectRow), findsOneWidget);
  });

  test('the dated entries become calendar items of the projects kind: label, project, span and record', () async {
    final book = await ProjectRepository(_door().call).book(ws);
    final day = DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day);
    final items = projectCalendarItems(book, day, day.add(const Duration(days: 1)));
    expect(items, hasLength(1));
    final work = items.single;
    expect(work.kind, CalendarKind.project);
    expect(work.kind.group, CalendarKind.session.group, reason: 'coloured as a class is');
    expect(work.title, 'Draft');
    expect(work.body, 'Website');
    expect(work.until!.difference(work.at), const Duration(minutes: 90));
    expect(work.link, isA<ProjectLink>().having((l) => l.id, 'id', 'p-1'));
    expect(projectCalendarItems(book, day.add(const Duration(days: 1)), day.add(const Duration(days: 2))), isEmpty);
  });
}
