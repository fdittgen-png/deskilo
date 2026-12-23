// SPDX-License-Identifier: AGPL-3.0-or-later
import 'project.dart';

/// The last day of a period of [count] [unit]s that starts on [day], both
/// days included. A month that has no such day ends on its own last day.
DateTime projectEnd(DateTime day, int count, ProjectDurationUnit unit) {
  if (unit == ProjectDurationUnit.months) {
    final last = DateTime(day.year, day.month + count + 1, 0);
    return day.day > last.day
        ? last
        : DateTime(last.year, last.month, day.day - 1);
  }
  return DateTime(
    day.year,
    day.month,
    day.day + count * (unit == ProjectDurationUnit.weeks ? 7 : 1) - 1,
  );
}

/// How many [unit]s last from [day] to [end], both days included; null when they are no whole number of them.
int? projectDuration(DateTime day, DateTime end, ProjectDurationUnit unit) {
  // days of the calendar, so a change to summer time does not shorten the count
  final days = DateTime.utc(end.year, end.month, end.day).difference(DateTime.utc(day.year, day.month, day.day)).inDays + 1;
  if (days < 1) return null;
  switch (unit) {
    case ProjectDurationUnit.days:
      return days;
    case ProjectDurationUnit.weeks:
      return days % DateTime.daysPerWeek == 0 ? days ~/ DateTime.daysPerWeek : null;
    case ProjectDurationUnit.months:
      final months = (end.year - day.year) * DateTime.monthsPerYear + end.month - day.month;
      for (final n in [months, months + 1]) {
        if (n > 0 && projectEnd(day, n, unit) == DateTime(end.year, end.month, end.day)) return n;
      }
      return null;
  }
}

/// A day as the server stores it: `yyyy-mm-dd`.
String projectDay(DateTime day) => day.toIso8601String().substring(0, 10);
