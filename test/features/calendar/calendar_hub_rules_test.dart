// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the calendar hub's rules, apart from its state.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/ui/calendar/calendar_view.dart';
import 'package:deskilo/features/calendar/presentation/screens/calendar_hub/calendar_hub_rules.dart';
import 'package:flutter_test/flutter_test.dart';

CalendarSelection _at(CalendarView view, DateTime anchor) =>
    CalendarSelection(view: view, anchor: anchor, firstWeekday: DateTime.monday);

CalendarItem _item(String id, DateTime at, CalendarKind kind) => CalendarItem(id: id, kind: kind, at: at, memberId: 'm-1', title: id);

void main() {
  group('the kinds asked for', () {
    test('a choice is asked as chosen', () {
      expect(askedCalendarKinds({CalendarKind.reservation}, validations: false), {CalendarKind.reservation});
    });
    test('with decisions on the timeline, no choice asks for everything the workspace offers', () {
      expect(askedCalendarKinds(null, validations: true), isNull);
    });
    test('with decisions off, the query never asks for them (#843)', () {
      final asked = askedCalendarKinds(null, validations: false)!;
      expect(asked, isNot(contains(CalendarKind.validation)));
      expect(asked, isNot(contains(CalendarKind.project)));
      expect(asked.length, CalendarKind.values.length - 2);
    });
    test('the projects\' work is the app\'s to read: never asked of the server (#5012)', () {
      expect(askedCalendarKinds({CalendarKind.session, CalendarKind.project}, validations: true), {CalendarKind.session});
      expect(askedCalendarKinds({CalendarKind.project}, validations: true), isEmpty);
    });
  });

  test('the projects\' chip stands directly beside the classes\' chip; every kind has its one chip (#5012)', () {
    expect(calendarChipOrder.toSet(), CalendarKind.values.toSet());
    expect(calendarChipOrder, hasLength(CalendarKind.values.length));
    expect(calendarChipOrder[calendarChipOrder.indexOf(CalendarKind.session) + 1], CalendarKind.project);
  });

  test('my bookings: nobody else, and the reservation as the one kind', () {
    expect(onlyMyBookings(null, {CalendarKind.reservation}), isTrue);
    expect(onlyMyBookings('m-2', {CalendarKind.reservation}), isFalse);
    expect(onlyMyBookings(null, null), isFalse);
    expect(onlyMyBookings(null, {CalendarKind.reservation, CalendarKind.invoice}), isFalse);
  });

  test('the plain range steps by its own length', () {
    final day = shiftedCalendarRange(DateTime(2026, 9, 2), DateTime(2026, 9, 2), 1);
    expect((day.from, day.to), (DateTime(2026, 9, 3), DateTime(2026, 9, 3)));
    final week = shiftedCalendarRange(DateTime(2026, 9), DateTime(2026, 9, 7), -1);
    expect((week.from, week.to), (DateTime(2026, 8, 25), DateTime(2026, 8, 31)));
  });

  group('the days a view lists', () {
    test('the agenda: thirty days from the anchor, across a month end', () {
      final days = calendarFeedDays(_at(CalendarView.agenda, DateTime(2026, 9, 20)));
      expect(days, hasLength(calendarAgendaDays));
      expect(days.first, DateTime(2026, 9, 20));
      expect(days.last, DateTime(2026, 9, 20 + calendarAgendaDays - 1));
    });
    test('the week: seven days from its first weekday', () {
      final days = calendarFeedDays(_at(CalendarView.week, DateTime(2026, 9, 3))); // a Thursday
      expect(days, hasLength(7));
      expect(days.first, DateTime(2026, 8, 31));
      expect(days.first.weekday, DateTime.monday);
    });
    test('the month: the selected day only', () {
      expect(calendarFeedDays(_at(CalendarView.month, DateTime(2026, 9, 3))), [DateTime(2026, 9, 3)]);
    });
  });

  group('what a feed shows of its page', () {
    final page = CalendarPage(subjectMemberId: 'm-1', locked: const {}, items: [
      _item('a', WorkspaceTime.at(2026, 9, 3, 10), CalendarKind.reservation),
      _item('b', WorkspaceTime.at(2026, 9, 4, 10), CalendarKind.reservation),
    ]);
    test('the agenda and the week show the whole page', () {
      expect(calendarFeedPage(_at(CalendarView.week, DateTime(2026, 9, 3)), page, WorkspaceTime.dateOf), same(page));
    });
    test("the month shows the selected day's items, and keeps whose page it is and what is locked", () {
      final shown = calendarFeedPage(_at(CalendarView.month, DateTime(2026, 9, 3)), page, WorkspaceTime.dateOf);
      expect(shown.items.map((i) => i.id), ['a']);
      expect(shown.subjectMemberId, 'm-1');
      expect(shown.locked, page.locked);
    });
  });

  test('the markers: each day its groups and its count', () {
    final markers = calendarDayMarkers([
      _item('a', WorkspaceTime.at(2026, 9, 3, 9), CalendarKind.reservation),
      _item('b', WorkspaceTime.at(2026, 9, 3, 15), CalendarKind.invoice),
      _item('c', WorkspaceTime.at(2026, 9, 5, 9), CalendarKind.reservation),
    ], WorkspaceTime.dateOf);
    expect(markers.counts, {DateTime(2026, 9, 3): 2, DateTime(2026, 9, 5): 1});
    expect(markers.groups[DateTime(2026, 9, 3)], {CalendarKind.reservation.group, CalendarKind.invoice.group});
    expect(markers.groups[DateTime(2026, 9, 5)], {CalendarKind.reservation.group});
  });
}
