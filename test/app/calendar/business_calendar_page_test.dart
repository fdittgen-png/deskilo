// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one calendar of a business: its tabs are what the business has and the person may do, the days are shared by all of
// them, the address says what is shown, and whatever the business has, the bell leads to the decision it counts.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/calendar/my_calendar.dart';
import 'package:deskilo/app/calendar/my_calendar_entries.dart';
import 'package:deskilo/app/calendar/places_calendar.dart';
import 'package:deskilo/app/desk_planner/desk_planner_page.dart';
import 'package:deskilo/app/desk_planner/planner_day_page.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/business_calendar.dart';
import '../../helpers/screens/desk_calendar.dart' show goTo, locationOf;

/// Each kind of business, and what its calendar holds for who runs it.
const _kinds = <String, (Map<String, Object?>, List<String>)>{
  'books places': ({'placeBooking': true, 'sessions': false}, ['mine', 'places', 'alerts']),
  'books places and plans classes': (
    {'placeBooking': true, 'sessions': true},
    ['mine', 'places', 'sessions', 'alerts'],
  ),
  'plans classes only': ({'placeBooking': false, 'sessions': true}, ['mine', 'sessions', 'alerts']),
  'does neither': ({'placeBooking': false, 'sessions': false}, ['mine', 'alerts']),
};

const _phone = Size(390, 844), _tablet = Size(768, 1024), _desk = Size(1440, 900);
const _months = '?board=places&view=month&day=2026-08-12&mode=resources';

final _decision = find.byKey(const ValueKey('pending-decisions-section-event-accept-e1'));
final _bell = find.byKey(const ValueKey('shell-events-bell'));

Finder _tab(String name) => find.byKey(ValueKey('calendar-tab-$name'));

List<String> _tabs(WidgetTester tester) => [
  for (final name in ['mine', 'places', 'sessions', 'alerts'])
    if (_tab(name).evaluate().isNotEmpty) name,
];

/// The whole app in a business with [flags], one decision waiting, on `/calendar[query]`.
Future<void> _pumpApp(WidgetTester tester, Map<String, Object?> flags, {Size size = _desk, String query = ''}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final waiting = WorkspaceEvent(
    id: 'e1',
    workspaceId: 'ws-1',
    type: EventType.payment,
    action: EventAction.created,
    actorMemberId: 'member-2',
    subjectMemberId: 'member-2',
    payload: const {'amount_cents': 1000},
    status: EventStatus.pending,
    createdAt: kTestNow,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: flags),
        events: FakeEventRepository()..events.add(waiting),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await goTo(tester, '/calendar$query');
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  for (final MapEntry(key: kind, value: (flags, tabs)) in _kinds.entries) {
    testWidgets('a business that $kind has $tabs', (tester) async {
      await pumpBusinessCalendar(tester, flags: flags);
      expect(_tabs(tester), tabs);
    });

    for (final size in const [_phone, _tablet, _desk]) {
      testWidgets('a business that $kind, ${size.width.toInt()} px: the bell opens the decision it counts', (
        tester,
      ) async {
        await _pumpApp(tester, flags, size: size);
        expect(_decision, findsNothing);
        await _tap(tester, _bell);
        expect(_decision, findsOneWidget);
        expect(find.byKey(const ValueKey('calendar-alerts-view')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('who may not plan the classes has no timetable among the tabs', (tester) async {
    await pumpBusinessCalendar(tester, flags: const {'sessions': true}, admin: false);
    expect(_tabs(tester), isNot(contains('sessions')));
  });

  testWidgets('the classes keep their planner, a day on a phone, and it moves the days of every tab', (tester) async {
    await _pumpApp(
      tester,
      _kinds['books places and plans classes']!.$1,
      query: '?board=sessions&day=2026-08-12&cols=practitioners',
    );
    expect(tester.widget<DeskPlannerPage>(find.byType(DeskPlannerPage)).query['cols'], 'practitioners');
    await _tap(tester, find.byKey(const ValueKey('planner-next')));
    expect(Uri.parse(locationOf(tester)).queryParameters, containsPair('day', '2026-08-19'));
    await _tap(tester, _tab('places'));
    final places = tester.widget<PlacesCalendar>(find.byType(PlacesCalendar)).controller;
    expect(places.anchor, Day.of(2026, 8, 19));

    tester.view.physicalSize = _phone;
    await tester.pump();
    await _tap(tester, _tab('sessions'));
    expect(find.byType(PlannerDayPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a desk opens on the places as rows, a phone on the person\'s own day', (tester) async {
    await pumpBusinessCalendar(tester);
    final places = tester.widget<PlacesCalendar>(find.byType(PlacesCalendar)).controller;
    expect((places.form, places.period), (BoardForm.resources, BoardPeriod.week));
    await tester.pumpWidget(const SizedBox());
    await pumpBusinessCalendar(tester, size: _phone);
    final mine = tester.widget<MyCalendar>(find.byType(MyCalendar)).controller;
    expect((mine.form, mine.period), (BoardForm.times, BoardPeriod.day));
  });

  testWidgets('the tabs share the days, and each keeps the form it was left in', (tester) async {
    await pumpBusinessCalendar(tester, query: '?board=mine&view=week&day=2026-08-12&mode=list');
    await _tap(tester, _tab('places'));
    final places = tester.widget<PlacesCalendar>(find.byType(PlacesCalendar)).controller;
    expect((places.anchor, places.period, places.form), (Day.of(2026, 8, 12), BoardPeriod.week, BoardForm.resources));
    places.step(1);
    await tester.pumpAndSettle();
    await _tap(tester, _tab('mine'));
    final mine = tester.widget<MyCalendar>(find.byType(MyCalendar)).controller;
    expect((mine.anchor, mine.form), (Day.of(2026, 8, 19), BoardForm.list));
  });

  testWidgets('the address follows every step, and the keys make them', (tester) async {
    await _pumpApp(tester, _kinds['books places']!.$1, query: '?board=places&view=week&day=2026-03-04');
    Future<Map<String, String>> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      return Uri.parse(locationOf(tester)).queryParameters;
    }

    expect((await press(LogicalKeyboardKey.arrowRight))['day'], '2026-03-11');
    await press(LogicalKeyboardKey.arrowLeft);
    expect((await press(LogicalKeyboardKey.arrowLeft))['day'], '2026-02-25');
    expect((await press(LogicalKeyboardKey.keyD))['view'], 'day');
    expect((await press(LogicalKeyboardKey.arrowRight))['day'], '2026-02-26');
    expect((await press(LogicalKeyboardKey.keyM))['view'], 'month');
    expect((await press(LogicalKeyboardKey.keyW))['view'], 'week');
    expect((await press(LogicalKeyboardKey.keyT))['day'], '2026-05-13');
  });

  testWidgets('the alerts, and back to the board as it was', (tester) async {
    await _pumpApp(tester, _kinds['books places']!.$1, query: _months);
    await _tap(tester, _bell);
    expect(_decision, findsOneWidget);
    await _tap(tester, _tab('places'));
    expect(_decision, findsNothing);
    expect(locationOf(tester), '/calendar$_months');
  });

  testWidgets('the path of the events opens the alerts, and the address names them', (tester) async {
    await _pumpApp(tester, _kinds['books places']!.$1, query: _months);
    await goTo(tester, '/events');
    expect(_decision, findsOneWidget);
    expect(locationOf(tester), '/calendar?view=alerts');
  });

  testWidgets('the alerts say how many wait, and a number that could not be read is a mark without one', (
    tester,
  ) async {
    await _pumpApp(tester, _kinds['books places']!.$1);
    expect(find.descendant(of: _tab('alerts'), matching: find.text('1')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await pumpBusinessCalendar(
      tester,
      overrides: [
        myPendingEventCountProvider.overrideWith((ref) async => throw StateError('the server did not answer')),
      ],
    );
    expect(find.descendant(of: _tab('alerts'), matching: find.text('0')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('the number waiting could not be read')), findsOneWidget);
  });

  testWidgets('a phone held sideways gets the height of its bar back, and the tools make room for the hours', (
    tester,
  ) async {
    await _pumpApp(tester, _kinds['books places']!.$1, size: const Size(360, 772), query: '?board=mine&view=day');
    final upright = tester.getSize(find.byType(ShellBottomBar)).height;
    tester.view.physicalSize = const Size(772, 360);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ShellBottomBar)).height, lessThan(upright));

    // down through the hours the tools make room, and the way back brings them
    final tools = find.byType(BoardToolbar<MyEntry>), board = find.byType(ScheduleBoard<MyEntry>);
    final room = tester.getSize(board).height;
    expect(tools, findsOneWidget);
    await tester.drag(board, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tools, findsNothing);
    expect(tester.getSize(board).height, greaterThan(room));
    final hours = find.descendant(
      of: board,
      matching: find.byWidgetPredicate((widget) => widget is Scrollable && widget.axis == Axis.vertical),
    );
    expect(tester.state<ScrollableState>(hours.first).position.extentAfter, 0, reason: 'the last hour is in sight');
    await tester.drag(board, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(tools, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (pref, first) in const [
    (WeekStartPref.sunday, DateTime.sunday),
    (WeekStartPref.monday, DateTime.monday),
    (WeekStartPref.saturday, DateTime.saturday),
  ]) {
    testWidgets('the week begins where the reader\'s does: ${pref.name}', (tester) async {
      await pumpBusinessCalendar(
        tester,
        query: '?board=places&view=week&day=2026-08-12',
        format: AppFormat(locale: 'en_US', currencyCode: 'EUR', weekStart: pref),
      );
      final places = tester.widget<PlacesCalendar>(find.byType(PlacesCalendar)).controller;
      expect(places.range.first.weekday, first);
      expect(places.range.contains(Day.of(2026, 8, 12)), isTrue);
    });
  }

  testWidgets('the board of one business is not what another opens on', (tester) async {
    await _pumpApp(tester, _kinds['books places']!.$1, query: _months);
    final container = ProviderScope.containerOf(tester.element(_bell));
    final workspaces = (container.read(workspaceRepositoryProvider) as FakeWorkspaceRepository).workspaces;
    workspaces.add(workspaces.first.copyWith(id: 'ws-2', name: 'Second'));
    container.invalidate(myWorkspacesProvider);
    container.read(activeWorkspaceIdProvider.notifier).activate('ws-2');
    await tester.pumpAndSettle();
    final places = tester.widget<PlacesCalendar>(find.byType(PlacesCalendar)).controller;
    expect((places.period, places.anchor), (BoardPeriod.week, Day.fromDate(kTestNow)));
  });

  testWidgets('a business without alerts is offered none, whatever a link asks', (tester) async {
    await pumpBusinessCalendar(tester, flags: const {'eventsTab': false}, query: '?view=alerts');
    expect(_tabs(tester), isNot(contains('alerts')));
    expect(find.byType(MyCalendar), findsOneWidget);
  });

  testWidgets('a member\'s bookings open from their page on who they are', (tester) async {
    final (:calendar, workspace: _) = await pumpBusinessCalendar(tester, query: '?board=mine&member=member-2');
    expect(calendar.queries.last.memberId, 'member-2');
  });

  testWidgets('a window made narrow keeps the tab and the days', (tester) async {
    await pumpBusinessCalendar(tester, query: '?board=places&view=week&day=2026-08-12');
    tester.view.physicalSize = _phone;
    await tester.pumpAndSettle();
    final places = tester.widget<PlacesCalendar>(find.byType(PlacesCalendar)).controller;
    expect((places.anchor, places.period), (Day.of(2026, 8, 12), BoardPeriod.week));
    expect(tester.takeException(), isNull);
  });
}
