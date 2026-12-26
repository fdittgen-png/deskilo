// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects as the rows of the calendar of classes: each project's dated work in its own row, opening the project; work
// without an hour stays off, a failed read says so with Try again, and who may not see the projects is offered no such rows.
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../features/projects/projects_fixture.dart';
import '../../helpers/board_finders.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/business_calendar.dart';

/// Today and tomorrow, as the server writes a time.
String _at(int day, int hour) =>
    DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day + day, hour).toIso8601String();

/// The project 'Website' with a dated time today at 14:00, tomorrow at 09:00, and an undated sale today.
FakeProjectDoor _door() => FakeProjectDoor(
  entries: [
    {...entry('t-1', 'Time', label: 'Draft', atTime: _at(0, 14)), 'day': _at(0, 14).substring(0, 10)},
    {...entry('t-2', 'Time', label: 'Review', atTime: _at(1, 9)), 'day': _at(1, 9).substring(0, 10)},
    {...entry('s-1', 'Sale', label: 'Hosting'), 'day': _at(0, 14).substring(0, 10)},
  ],
);

/// The same project with an event today that has no hour.
FakeProjectDoor _wholeDayDoor() => FakeProjectDoor(
  entries: [
    {...entry('e-1', 'Event', label: 'Site visit'), 'day': _at(0, 14).substring(0, 10)},
  ],
);

Future<void> _pump(WidgetTester tester, FakeProjectDoor door, {bool projects = true}) async {
  await pumpBusinessCalendar(
    tester,
    flags: {'sessions': true, 'invoicing': true, 'standaloneInvoicing': projects},
    query: '?board=sessions&view=week&cols=projects',
    overrides: [projectCommandProvider.overrideWithValue(door.call)],
  );
}

void main() {
  testWidgets('an event without an hour is a whole day in the row of its project', (tester) async {
    await _pump(tester, _wholeDayDoor());
    final board = tester.widget<ScheduleBoard<Object?>>(find.byWidgetPredicate((w) => w is ScheduleBoard));
    final visit = board.items.single;
    expect(visit.placement.allDay, isTrue);
    expect(visit.placement.resourceId, board.resources.single.id);
  });

  testWidgets('each project has a row of its dated work, which opens the project', (tester) async {
    await _pump(tester, _door());
    final board = tester.widget<ScheduleBoard<Object?>>(find.byWidgetPredicate((w) => w is ScheduleBoard));
    expect(board.resources.map((row) => row.title), ['Website']);
    expect(board.items.map((item) => item.title), unorderedEquals(['Draft', 'Review']), reason: 'a sale has no hour');
    expect(find.byKey(const ValueKey('planner-draft')), findsNothing, reason: 'a project is not planned here');
    await tester.tap(boardItem(board.items.first.id));
    await tester.pumpAndSettle();
    expect(find.text('went to /money/projects/p-1?part=work'), findsOneWidget);
  });

  testWidgets('work that cannot be read says so with Try again, and then stands there', (tester) async {
    final door = _door()..failures['dated'] = Exception('down');
    await _pump(tester, door);
    final again = find.byKey(const ValueKey('inline-banner-action'));
    expect(again, findsOneWidget);
    door.failures.clear();
    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(again, findsNothing);
    expect(boardEntry('Draft'), findsWidgets);
  });

  testWidgets('who sees no projects gets the rooms instead, and is not offered them', (tester) async {
    final door = _door();
    await _pump(tester, door, projects: false);
    expect(find.byTooltip('By room'), findsOneWidget);
    expect(find.byTooltip('By project'), findsNothing);
    expect([...door.callsOf('projects'), ...door.callsOf('dated')], isEmpty);
  });
}
