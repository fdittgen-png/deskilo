// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A practitioner's week as a person writes it: the same hours of several days are one line. The server keeps a row for
// each day; the lines are made of these rows and give the same rows back.
import 'session_resources.dart';

/// One line of a week: the days that have these hours (1 Monday .. 7 Sunday), none while the line is being written.
typedef WeekLine = ({Set<int> days, int startMinute, int endMinute});

/// The lines of [hours], by their first day and start: days with the same hours share one.
List<WeekLine> weekLinesOf(Iterable<WeeklyHours> hours) {
  final lines = <WeekLine>[];
  for (final span in PractitionerHours.sortedWeekly(hours)) {
    final same = lines.where(
      (line) =>
          line.startMinute == span.startMinute &&
          line.endMinute == span.endMinute &&
          // the same hours kept twice stay two, so that the overlap is said and not lost
          !line.days.contains(span.weekday),
    );
    if (same.firstOrNull case final line?) {
      line.days.add(span.weekday);
    } else {
      lines.add((days: {span.weekday}, startMinute: span.startMinute, endMinute: span.endMinute));
    }
  }
  return lines;
}

/// The hours of [lines], one span for each of their days, in order of day and start.
List<WeeklyHours> weeklyHoursOf(Iterable<WeekLine> lines) => PractitionerHours.sortedWeekly([
  for (final line in lines)
    for (final day in line.days) (weekday: day, startMinute: line.startMinute, endMinute: line.endMinute),
]);

/// The problem of each of [lines] that has one on any of its days, by its index.
Map<int, HoursProblem> weekLineProblems(List<WeekLine> lines) {
  final spans = [
    for (final (index, line) in lines.indexed)
      for (final day in line.days)
        (line: index, hours: (weekday: day, startMinute: line.startMinute, endMinute: line.endMinute)),
  ];
  final problems = PractitionerHours.weeklyProblems([for (final span in spans) span.hours]);
  return {for (final MapEntry(:key, :value) in problems.entries) spans[key].line: value};
}
