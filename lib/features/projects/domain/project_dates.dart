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

/// A day as the server stores it: `yyyy-mm-dd`.
String projectDay(DateTime day) => day.toIso8601String().substring(0, 10);
