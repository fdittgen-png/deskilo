// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person's dates in a business: every kind on one board, narrowed for the server and not only on screen, each leading
// where it belongs; what may not be seen or could not be read is said; a booking of one's own is carried to another hour.
import 'package:deskilo/app/calendar/my_calendar.dart';
import 'package:deskilo/app/calendar/my_calendar_entries.dart';
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../features/projects/projects_fixture.dart';
import '../../helpers/board_finders.dart';
import '../../helpers/fake_calendar_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/business_calendar.dart';
import '../../helpers/screens/desk_calendar.dart';

const _phone = Size(390, 844);

CalendarItem _row(
  CalendarKind kind,
  String title,
  int hour, {
  CalendarLink? link,
  int? cents,
  String member = 'member-1',
}) => CalendarItem(
  kind: kind,
  id: title,
  at: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, hour),
  until: kind == CalendarKind.session || kind == CalendarKind.reservation
      ? DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, hour + 1)
      : null,
  memberId: member,
  title: title,
  amountCents: cents,
  currency: cents == null ? null : 'EUR',
  link: link,
);

FakeCalendarRepository _dates() => FakeCalendarRepository()
  ..items.addAll([
    _row(CalendarKind.reservation, 'Desk A1', 7, link: const ReservationLink('res-1')),
    _row(CalendarKind.session, 'Yoga', 9, link: const SessionLink('s-1')),
    _row(CalendarKind.payment, 'Rent', 10, link: const LedgerLink('2026-05'), cents: 4000),
  ]);

Finder _entry(String title) => find.bySemanticsLabel(RegExp('^${RegExp.escape(title)}'));

Future<void> _choose(WidgetTester tester, CalendarKind kind) async {
  await pressBoardTool(tester, 'filters');
  await press(tester, find.byKey(ValueKey('calendar-kind-${kind.wire}')));
  await press(tester, find.byKey(const ValueKey('board-filters-close')));
}

void main() {
  testWidgets('a phone shows the day, with bookings, classes and money on one board', (tester) async {
    final (:calendar, workspace: _) = await pumpBusinessCalendar(tester, calendar: _dates(), size: _phone);
    expect(find.byType(MyCalendar), findsOneWidget);
    for (final title in ['Desk A1', 'Yoga', 'Rent']) {
      expect(_entry(title), findsWidgets, reason: title);
    }
    final asked = calendar.queries.last;
    expect((asked.kinds, asked.memberId), (null, null));
    expect(asked.to.difference(asked.from), const Duration(days: 7), reason: 'the days above the day show dots');
  });

  testWidgets('a chosen kind is asked of the server, stands under the tools and is taken off there', (tester) async {
    final (:calendar, workspace: _) = await pumpBusinessCalendar(tester, calendar: _dates(), size: _phone);
    await _choose(tester, CalendarKind.payment);
    expect(calendar.queries.last.kinds, {CalendarKind.payment});
    expect(_entry('Rent'), findsWidgets);
    expect(_entry('Yoga'), findsNothing);
    final chip = find.byKey(const ValueKey('board-filter-payment'));
    await press(tester, find.descendant(of: chip, matching: find.byIcon(Icons.clear)));
    expect(calendar.queries.last.kinds, isNull);
    expect(_entry('Yoga'), findsWidgets);
  });

  testWidgets('a kind the person may not see is named', (tester) async {
    await pumpBusinessCalendar(tester, calendar: _dates()..locked = {CalendarKind.payment}, size: _phone);
    expect(find.byKey(const ValueKey('calendar-locked')), findsOneWidget);
    expect(_entry('Rent'), findsNothing);
  });

  testWidgets('dates that could not be read are said, never shown as free days, and Try again reads them', (
    tester,
  ) async {
    final calendar = _dates()..failure = Exception('down');
    await pumpBusinessCalendar(tester, calendar: calendar, size: _phone);
    final board = tester.widget<ScheduleBoard<MyEntry>>(find.byType(ScheduleBoard<MyEntry>));
    expect(board.complete, isFalse, reason: 'the hours stand and are not called free');
    expect(find.bySemanticsLabel(RegExp('0 entries')), findsNothing);
    calendar.failure = null;
    await press(tester, find.text('Try again'));
    expect(_entry('Yoga'), findsWidgets);
  });

  testWidgets('pulled down, it shows what was booked elsewhere meanwhile', (tester) async {
    final (:calendar, workspace: _) = await pumpBusinessCalendar(
      tester,
      calendar: _dates(),
      size: _phone,
      query: '?board=mine&view=day&mode=list',
    );
    calendar.items.add(_row(CalendarKind.reservation, 'Desk B2', 13, link: const ReservationLink('res-2')));
    expect(_entry('Desk B2'), findsNothing);
    await tester.fling(_entry('Desk A1').first, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(_entry('Desk B2'), findsWidgets);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
  });

  testWidgets('a read that fails later keeps the entries under its message', (tester) async {
    final (:calendar, workspace: _) = await pumpBusinessCalendar(
      tester,
      calendar: _dates(),
      size: _phone,
      query: '?board=mine&view=day&mode=list',
    );
    calendar.failure = Exception('down');
    await tester.fling(_entry('Desk A1').first, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(_entry('Desk A1'), findsWidgets);
  });

  testWidgets('an entry leads where it belongs', (tester) async {
    await pumpBusinessCalendar(tester, calendar: _dates(), size: _phone);
    await press(tester, _entry('Yoga').first);
    expect(find.textContaining('s-1'), findsOneWidget);
  });

  testWidgets('only who may look at others chooses whose calendar it is', (tester) async {
    await pumpBusinessCalendar(tester, admin: false, size: _phone);
    await pressBoardTool(tester, 'filters');
    expect(find.byKey(const ValueKey('my-calendar-whose')), findsNothing);
  });

  testWidgets('another member\'s dates are asked for by name and said under the tools', (tester) async {
    final (:calendar, workspace: _) = await pumpBusinessCalendar(tester, size: _phone);
    await pressBoardTool(tester, 'filters');
    await press(tester, find.byKey(const ValueKey('my-calendar-whose')));
    await press(tester, find.text('Ana').last);
    expect(calendar.queries.last.memberId, 'member-2');
    await press(tester, find.byKey(const ValueKey('board-filters-close')));
    expect(
      find.descendant(of: find.byKey(const ValueKey('board-filter-member')), matching: find.text('Ana')),
      findsOneWidget,
    );
  });

  testWidgets('a project\'s dated work stands beside the classes and opens its project', (tester) async {
    String today(int hour) => DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, hour).toIso8601String();
    final door = FakeProjectDoor(
      entries: [
        {...entry('t-1', 'Time', label: 'Draft', atTime: today(12)), 'day': today(12).substring(0, 10)},
        {...entry('s-1', 'Sale', label: 'Hosting'), 'day': today(12).substring(0, 10)},
      ],
    );
    final calendar = _dates();
    await pumpBusinessCalendar(
      tester,
      calendar: calendar,
      flags: const {'invoicing': true, 'standaloneInvoicing': true},
      size: const Size(390, 1400),
      overrides: [projectCommandProvider.overrideWithValue(door.call)],
    );
    expect(_entry('Draft'), findsWidgets);
    expect(_entry('Hosting'), findsNothing, reason: 'a sale has a day and no hour');
    await _choose(tester, CalendarKind.project);
    expect(calendar.queries.last.kinds, isEmpty, reason: 'the server is asked for nothing');
    await press(tester, _entry('Draft').first);
    expect(find.textContaining('p-1'), findsOneWidget);
  });

  testWidgets('without everything dated in one calendar it holds the bookings alone', (tester) async {
    final (:calendar, workspace: _) = await pumpBusinessCalendar(
      tester,
      calendar: _dates(),
      flags: const {'calendarHub': false},
      size: _phone,
    );
    expect(calendar.queries.last.kinds, {CalendarKind.reservation});
    expect(_entry('Yoga'), findsNothing);
  });

  testWidgets('without the calendar\'s views it is a list', (tester) async {
    await pumpBusinessCalendar(tester, calendar: _dates(), flags: const {'calendarViews': false}, size: _phone);
    expect(tester.widget<ScheduleBoard<MyEntry>>(find.byType(ScheduleBoard<MyEntry>)).controller.form, BoardForm.list);
    expect(_entry('Yoga'), findsOneWidget);
  });

  testWidgets('a booking of one\'s own is carried to a later hour and Undo takes it back; a whole room is not', (
    tester,
  ) async {
    final journey = await pumpDeskCalendar(tester, query: '?board=mine&view=week&day=${demoToday()}');
    DateTime stored(String id) =>
        journey.fixture.reservations.reservations.singleWhere((booking) => booking.id == id).startsAt;
    final items = tester.widget<ScheduleBoard<MyEntry>>(find.byType(ScheduleBoard<MyEntry>)).items;
    final hour = tester.getTopLeft(find.text('11:00')).dy - tester.getTopLeft(find.text('10:00')).dy;
    final desk = items.singleWhere((item) => item.data.booking?.id == 'demo-ada-tomorrow'), begins = desk.start;
    await carry(tester, boardItem(desk.id), Offset(0, hour));
    expect(stored('demo-ada-tomorrow').difference(begins), const Duration(hours: 1));
    expect(tester.getSemantics(boardItem(desk.id)).label, contains('10:00–14:00'));
    await press(tester, find.text('Undo'));
    expect(stored('demo-ada-tomorrow').difference(begins), Duration.zero);

    // the business decides about each booking of a whole room, so such a booking keeps its time
    final room = items.firstWhere((item) => item.title == 'Studio' && item.start.isAfter(begins));
    expect(room.data.booking!.seatId, isNull);
    expect(room.acts, isEmpty);
  });

  for (final width in const [320.0, 390.0, 1280.0]) {
    for (final scale in const [1.0, 1.3]) {
      testWidgets('nothing is cut off at ${width.toInt()} px and text × $scale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final view in const ['day', 'three_days', 'week', 'month']) {
          for (final mode in const ['times', 'list']) {
            await pumpBusinessCalendar(
              tester,
              calendar: _dates(),
              size: Size(width, 844),
              query: '?board=mine&view=$view&mode=$mode',
            );
            expect(tester.takeException(), isNull, reason: '$view as $mode');
          }
        }
      });
    }
  }
}
