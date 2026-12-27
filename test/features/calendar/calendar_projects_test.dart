// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects' dated work on the calendar: a recorded time or a task with its hour stands among the entries of its day
// and opens its project's record. Undated work and the project itself stay off. The filters choose it like any kind, it is
// offered to who may see the projects only; on another member's calendar it shows the work that member does (from a server
// that does not say who does it, the work they recorded), and a failed read says so without hiding the rest.
import 'dart:async';

import 'package:deskilo/app/calendar/my_calendar_entries.dart' show MyEntry;
import 'package:deskilo/app/projects_calendar.dart';
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/core/ui/board/app_board.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_milestone_day.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/fake_calendar_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/business_calendar.dart';
import '../projects/projects_fixture.dart';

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
String _today(int hour) => DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, hour).toIso8601String();

Map<String, dynamic> _work(String id, String label, int hour, {String kind = 'Time', String? by, ProjectDoer? doer}) => {
  ...entry(id, kind, label: label, atTime: _today(hour)),
  'day': _today(hour).substring(0, 10),
  'created_by_user': ?by,
  if (doer != null) 'worker': doer.member,
};

/// An event on the day [ahead] days from today, without an hour.
Map<String, dynamic> _wholeDay(String id, String label, {int ahead = 0, ProjectDoer? doer}) => {
  ...entry(id, 'Event', label: label),
  'day': DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day + ahead).toIso8601String().substring(0, 10),
  if (doer != null) 'worker': doer.member,
};

/// The board of the calendar on screen.
ScheduleBoard<Object?> _board(WidgetTester tester) =>
    tester.widget<ScheduleBoard<Object?>>(find.byWidgetPredicate((w) => w is ScheduleBoard));

/// A door holding the project 'Website' with a dated time (12:00, 90 minutes) and an undated sale of the same day.
FakeProjectDoor _door() => FakeProjectDoor(
  entries: [
    _work('t-1', 'Draft', 12),
    {...entry('s-1', 'Sale', label: 'Hosting'), 'day': _today(12).substring(0, 10)},
  ],
);

Future<FakeCalendarRepository> _pump(
  WidgetTester tester,
  FakeProjectDoor door, {
  bool admin = true,
  List<Override> overrides = const [],
}) async {
  final (:calendar, workspace: _) = await pumpBusinessCalendar(
    tester,
    calendar: FakeCalendarRepository()..items.add(_yoga),
    flags: const {'sessions': true, 'invoicing': true, 'standaloneInvoicing': true},
    admin: admin,
    size: const Size(390, 1400),
    overrides: [projectCommandProvider.overrideWithValue(door.call), ...overrides],
  );
  return calendar;
}

/// The own calendar over [door] in a business with a second member, Ana (member-2, the account user-2).
Future<void> _pumpWithAna(WidgetTester tester, FakeProjectDoor door) async {
  final workspace =
      FakeWorkspaceRepository.withWorkspace(
          featureFlags: const {'sessions': true, 'invoicing': true, 'standaloneInvoicing': true},
        )
        ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
        ..otherMembers.add(
          const Member(
            id: 'member-2',
            workspaceId: 'ws-1',
            userId: 'user-2',
            isAdmin: false,
            isOwner: false,
            status: MemberStatus.active,
          ),
        );
  await pumpBusinessCalendar(
    tester,
    workspace: workspace,
    size: const Size(390, 1400),
    query: '?board=mine&view=day',
    overrides: [projectCommandProvider.overrideWithValue(door.call)],
  );
}

/// Changes to Ana's calendar.
Future<void> _showAna(WidgetTester tester) async {
  await pressBoardTool(tester, 'filters');
  await tester.tap(find.byKey(const ValueKey('my-calendar-whose')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ana').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('board-filters-close')));
  await tester.pumpAndSettle();
}

/// Chooses or lets go of [kind] in the filters.
Future<void> _toggle(WidgetTester tester, CalendarKind kind) async {
  await pressBoardTool(tester, 'filters');
  await tester.tap(find.byKey(ValueKey('calendar-kind-${kind.wire}')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('board-filters-close')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an event without an hour is an all-day item', (tester) async {
    await _pump(
      tester,
      FakeProjectDoor(
        entries: [_wholeDay('e-1', 'Site visit'), _wholeDay('e-2', 'Later', ahead: 40), entry('t-1', 'Time', label: 'Notes')],
      ),
    );
    final items = _board(tester).items;
    final visit = items.where((item) => item.title == 'Site visit · Website').single;
    expect(visit.placement.allDay, isTrue);
    expect(visit.placement.end.difference(visit.placement.start), const Duration(days: 1));
    expect(items.where((item) => item.title.startsWith('Later')), isEmpty, reason: 'a day that is not shown');
    expect(items.where((item) => item.title.startsWith('Notes')), isEmpty, reason: 'recorded time has no day of its own');
    expect(find.bySemanticsLabel(RegExp('Site visit.*all day', caseSensitive: false)), findsWidgets);
  });

  testWidgets('a member sees the work they do themselves, once, and is led to their page Time', (tester) async {
    final door = FakeProjectDoor(entries: [_work('t-9', 'Of somebody else', 11)])
      ..answers['mine'] = {
        'projects': [
          {'id': 'p-1', 'title': 'Website', 'starts': '2026-01-01', 'ends': null, 'closed_on': null},
        ],
        'entries': [
          {..._work('t-1', 'Draft', 12), 'state': 'awaiting'},
          {..._work('t-2', 'Declined', 14), 'state': 'returned'},
        ],
        'events': [
          {..._wholeDay('e-1', 'Site visit'), 'done_on': null},
          {..._work('e-2', 'Kick-off', 9, kind: 'Event'), 'done_on': null},
        ],
      };
    await pumpBusinessCalendar(
      tester,
      flags: const {'sessions': true, 'invoicing': true, 'standaloneInvoicing': true, 'projectTime': true},
      size: const Size(390, 1400),
      query: '?board=mine&view=day',
      calendar: FakeCalendarRepository()..items.add(_yoga),
      overrides: [
        projectCommandProvider.overrideWithValue(door.call),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.recordProjectTime}),
      ],
    );
    final work = _board(tester).items.where((item) => item.title.endsWith('· Website'));
    expect(work.map((item) => item.title), unorderedEquals(['Draft · Website', 'Kick-off · Website', 'Site visit · Website']));
    expect(boardEntry('Yoga · Studio 1'), findsWidgets, reason: 'a class at the same hour stands for itself');
    expect(door.callsOf('dated'), isEmpty, reason: 'the book of the business is not asked for');
    final page = tester.widget<AppBoard<MyEntry>>(find.byKey(const ValueKey('my-calendar')));
    final events = eventsOf(page.items!, days: page.controller.range, zone: page.zone, uid: (item) => item.id);
    expect(events.where((event) => event.allDay), hasLength(1), reason: 'the file says the whole day too');
    await tester.tap(boardEntry('Kick-off · Website').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('/time'), findsOneWidget);
  });

  test('a day of 25 hours and a range that ends at midnight hold each event once', () {
    final paris = WorkspaceCalendar(
      timezone: 'Europe/Paris',
      openWeekdays: const [1, 2, 3, 4, 5],
      workHours: WorkHours.defaults,
      closures: const [],
    );
    const book = MemberTimeBook(
      tasks: [
        MemberTask(id: 'sat', project: 'p-1', day: '2026-10-24', minutes: 0, label: 'Saturday'),
        MemberTask(id: 'sun', project: 'p-1', day: '2026-10-25', minutes: 0, label: 'Sunday'),
        MemberTask(id: 'mon', project: 'p-1', day: '2026-10-26', minutes: 0, label: 'Monday'),
      ],
    );
    List<String> of(DateTime from, DateTime to) => [
      for (final item in memberCalendarItems(book, CalendarDays(from, to, paris))) item.title,
    ];
    final sunday = DateTime.utc(2026, 10, 24, 22), monday = DateTime.utc(2026, 10, 25, 23);
    expect(of(sunday, monday), ['Sunday']);
    expect(of(sunday.subtract(const Duration(days: 1)), sunday), ['Saturday']);
    expect(of(sunday.subtract(const Duration(days: 1)), monday.add(const Duration(days: 1))), ['Saturday', 'Sunday', 'Monday']);
    expect(memberCalendarItems(book, CalendarDays(sunday, monday, paris)).single.at, sunday);
  });

  testWidgets('the filters choose the projects like any kind, and the server is never asked for them', (tester) async {
    final calendar = await _pump(tester, _door());
    expect(boardEntry('Yoga · Studio 1'), findsWidgets);
    expect(boardEntry('Draft · Website'), findsWidgets);
    expect(find.textContaining('Hosting'), findsNothing, reason: 'a sale with no hour stays off the calendar');

    await _toggle(tester, CalendarKind.session);
    expect(boardEntry('Yoga · Studio 1'), findsWidgets);
    expect(boardEntry('Draft · Website'), findsNothing, reason: 'classes alone leave the projects out');

    await _toggle(tester, CalendarKind.project);
    expect(boardEntry('Draft · Website'), findsWidgets);
    expect(calendar.queries.last.kinds, {CalendarKind.session});

    await _toggle(tester, CalendarKind.session);
    expect(boardEntry('Draft · Website'), findsWidgets);
    expect(boardEntry('Yoga · Studio 1'), findsNothing);
    expect(calendar.queries.last.kinds, isEmpty, reason: 'the projects alone ask the server for nothing');
  });

  testWidgets('another member\'s calendar shows the work that member recorded, and none of anybody else\'s', (
    tester,
  ) async {
    final door = FakeProjectDoor(
      entries: [
        _work('t-1', 'Draft', 12, by: 'user-1'),
        _work('e-2', 'Kick-off', 10, kind: 'Event', by: 'user-2'),
        _work('t-3', 'Fixes', 14, by: 'user-2'),
      ],
    );
    await _pumpWithAna(tester, door);
    expect(boardEntry('Draft · Website'), findsWidgets, reason: 'the own calendar shows all the dated work');

    await _showAna(tester);
    expect(boardEntry('Kick-off · Website'), findsWidgets, reason: 'her planned work');
    expect(boardEntry('Fixes · Website'), findsWidgets, reason: 'her recorded time');
    expect(boardEntry('Draft · Website'), findsNothing, reason: 'recorded by somebody else');
  });

  testWidgets('another member\'s calendar shows the work that member does, whoever recorded it', (tester) async {
    await _pumpWithAna(
      tester,
      FakeProjectDoor(
        entries: [
          _work('t-1', 'Draft', 12, by: 'user-2', doer: (member: 'member-1')),
          _work('e-2', 'Kick-off', 10, kind: 'Event', by: 'user-1', doer: (member: 'member-2')),
          _work('e-3', 'Fair', 14, kind: 'Event', by: 'user-2', doer: (member: null)),
        ],
      ),
    );
    await _showAna(tester);
    expect(boardEntry('Kick-off · Website'), findsWidgets, reason: 'given to her by somebody else');
    expect(boardEntry('Draft · Website'), findsNothing, reason: 'she recorded it, he does it');
    expect(boardEntry('Fair · Website'), findsNothing, reason: 'nobody does it yet');
  });

  testWidgets('a book that says who does what does not wait for the members; one of before does', (tester) async {
    Future<AsyncValue<List<CalendarItem>>> read(Map<String, dynamic> work) async {
      late AsyncValue<List<CalendarItem>> seen;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            ...standardTestOverrides(),
            projectCommandProvider.overrideWithValue(FakeProjectDoor(entries: [work]).call),
            workspaceMembersProvider.overrideWith((ref) => Completer<List<Member>>().future),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              final day = DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day);
              seen = projectsOnCalendar.items(ref, day, day.add(const Duration(days: 1)), memberId: 'member-2');
              return const SizedBox();
            },
          ),
        ),
      );
      await settle(tester);
      return seen;
    }

    final knowing = await read(_work('t-1', 'Draft', 12, doer: (member: 'member-2')));
    expect(knowing.value?.single.title, 'Draft');
    expect((await read(_work('t-1', 'Draft', 12, by: 'user-2'))).isLoading, isTrue);
  });

  testWidgets('who may not see the projects has neither their work nor its filter', (tester) async {
    final door = _door();
    await _pump(
      tester,
      door,
      overrides: [
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.makeReservations}),
      ],
    );
    expect(boardEntry('Yoga · Studio 1'), findsWidgets);
    expect(boardEntry('Draft · Website'), findsNothing);
    expect([...door.callsOf('projects'), ...door.callsOf('dated')], isEmpty, reason: 'the projects are not even read');
    await pressBoardTool(tester, 'filters');
    expect(find.byKey(const ValueKey('calendar-kind-project')), findsNothing);
    expect(find.byKey(const ValueKey('calendar-kind-session')), findsOneWidget);
  });

  testWidgets('a failed read of the projects says so with Try again and keeps the classes; the retry shows the work', (
    tester,
  ) async {
    final door = _door()..failures['dated'] = Exception('down');
    await _pump(tester, door);
    expect(boardEntry('Yoga · Studio 1'), findsWidgets);
    expect(boardEntry('Draft · Website'), findsNothing);
    final again = find.byKey(const ValueKey('inline-banner-action'));
    expect(again, findsOneWidget);
    door.failures.clear();
    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(again, findsNothing);
    expect(boardEntry('Draft · Website'), findsWidgets);
  });

  testWidgets('the calendar asks for the work of the days it shows, not for that of a project', (tester) async {
    final door = _door();
    await _pump(tester, door);
    expect(door.callsOf('entries'), isEmpty);
    expect(door.callsOf('dated'), isNotEmpty);
    for (final (_, data) in door.callsOf('dated')) {
      final from = DateTime.parse('${data['from']}'), to = DateTime.parse('${data['to']}');
      expect(from.isAfter(kTestNow) || to.isBefore(kTestNow), isFalse, reason: 'today is among the days shown');
      expect(to.difference(from), lessThan(const Duration(days: 62)));
    }
  });

  test('a milestone with a day is an item of the whole day that leads to the milestones of its project', () async {
    final day = DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day), due = day.toIso8601String().substring(0, 10);
    final projects = await ProjectRepository(_door().call).projects(ws);
    ProjectMilestoneDay on(String? due) =>
        (id: 'm-1', project: 'p-1', title: 'First draft agreed', due: due, state: ProjectMilestoneState.planned);
    List<CalendarItem> items(String? due) => milestoneCalendarItems(
      projects.withWork(ProjectBook(milestones: [on(due)])),
      CalendarDays(day, day.add(const Duration(days: 1)), null),
    );
    final item = items(due).single;
    expect((item.title, item.body, item.allDay), ('First draft agreed', 'Website', true));
    expect(item.link, isA<ProjectLink>().having((l) => l.id, 'id', 'p-1').having((l) => l.milestones, 'milestones', isTrue));
    expect(items(null), isEmpty);
    expect(items('2020-01-01'), isEmpty);
  });

  test('the dated entries become calendar items of the projects kind: label, project, span and record', () async {
    final day = DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day);
    final repository = ProjectRepository(_door().call);
    final book = (await repository.projects(ws)).withWork(await repository.dated(ws, day, day.add(const Duration(days: 2))));
    final work = projectCalendarItems(book, CalendarDays(day, day.add(const Duration(days: 1)), null)).single;
    expect(work.kind, CalendarKind.project);
    expect(work.kind.group, CalendarKind.session.group, reason: 'coloured as a class is');
    expect(work.title, 'Draft');
    expect(work.body, 'Website');
    expect(work.until!.difference(work.at), const Duration(minutes: 90));
    expect(work.link, isA<ProjectLink>().having((l) => l.id, 'id', 'p-1'));
    expect(projectCalendarItems(book, CalendarDays(day.add(const Duration(days: 1)), day.add(const Duration(days: 2)), null)), isEmpty);
  });
}
