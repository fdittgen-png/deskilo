// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the calendar hub's rules, apart from its state: which kinds to ask for, how the plain range steps,
// which days a view lists and what its feed shows, and the markers of a day picker. Pure: no widget, no provider,
// and no workspace clock: the caller says which day a moment falls on ([dayOf], the workspace's calendar).
import '../../../../../core/calendar/calendar_item.dart';
import '../../../../../core/ui/calendar/calendar_view.dart';

/// The kinds to ask for: null means "everything the workspace offers", which is not the same as everything the
/// server knows. #843 -- with decisions off the timeline, the query never asks for them. #5012 -- nor for the
/// projects' work, which the app reads itself: chosen alone, the server is asked for nothing.
Set<CalendarKind>? askedCalendarKinds(Set<CalendarKind>? chosen, {required bool validations}) {
  if (chosen != null) return {...chosen}..remove(CalendarKind.project);
  if (validations) return null;
  return CalendarKind.values.toSet()..remove(CalendarKind.validation)..remove(CalendarKind.project);
}

/// #5012 -- the kinds in the order of the filter chips: the projects' work directly beside the classes, every other
/// kind where it always stood.
final List<CalendarKind> calendarChipOrder = [
  for (final kind in CalendarKind.values)
    if (kind != CalendarKind.project) ...[kind, if (kind == CalendarKind.session) CalendarKind.project],
];

/// #5012 -- [page] with the projects' work beside its items: what the day markers count.
CalendarPage withCalendarProjects(CalendarPage page, List<CalendarItem> projects) => projects.isEmpty
    ? page
    : CalendarPage(subjectMemberId: page.subjectMemberId, locked: page.locked, items: [...page.items, ...projects]);

/// "My bookings": nobody else's calendar, and the reservation as the one kind.
bool onlyMyBookings(String? memberId, Set<CalendarKind>? kinds) =>
    memberId == null && kinds?.length == 1 && kinds!.contains(CalendarKind.reservation);

/// The plain selector's day or range, moved by [steps] of its own length.
({DateTime from, DateTime to}) shiftedCalendarRange(DateTime from, DateTime to, int steps) {
  final span = to.difference(from).inDays + 1;
  return (from: from.add(Duration(days: steps * span)), to: to.add(Duration(days: steps * span)));
}

/// The days a view lists: the agenda's thirty from the anchor, the week's seven, the month's selected day.
List<DateTime> calendarFeedDays(CalendarSelection s) => switch (s.view) {
      CalendarView.agenda => [
          for (var i = 0; i < calendarAgendaDays; i++) DateTime(s.anchor.year, s.anchor.month, s.anchor.day + i),
        ],
      CalendarView.week => [
          for (var i = 0; i < 7; i++) DateTime(s.weekStart.year, s.weekStart.month, s.weekStart.day + i),
        ],
      CalendarView.month => [s.anchor],
    };

/// What a view's feed shows of its page: the whole agenda or week; of the month (one fetch feeds the markers and
/// the day), the selected day only.
CalendarPage calendarFeedPage(CalendarSelection s, CalendarPage page, DateTime Function(DateTime at) dayOf) {
  if (s.view != CalendarView.month) return page;
  return CalendarPage(
    subjectMemberId: page.subjectMemberId,
    locked: page.locked,
    items: [
      for (final item in page.items)
        if (_sameDay(dayOf(item.at), s.anchor)) item,
    ],
  );
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// The markers of a month grid or a week strip: the groups each day carries and how many items it holds.
({Map<DateTime, Set<CalendarGroup>> groups, Map<DateTime, int> counts}) calendarDayMarkers(
    Iterable<CalendarItem> items, DateTime Function(DateTime at) dayOf) {
  final groups = <DateTime, Set<CalendarGroup>>{};
  final counts = <DateTime, int>{};
  for (final item in items) {
    final d = dayOf(item.at);
    final day = DateTime(d.year, d.month, d.day);
    groups.putIfAbsent(day, () => {}).add(item.kind.group);
    counts[day] = (counts[day] ?? 0) + 1;
  }
  return (groups: groups, counts: counts);
}
