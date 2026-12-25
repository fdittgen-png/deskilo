// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The numbered weeks of ISO 8601: Monday to Sunday for every reader, whatever day their calendar starts on (that is
// core/i18n/week_start.dart). Dates are midnights UTC: they name a day, not an instant.
import 'calendar_days.dart';

/// The Monday of the week [day] is in.
DateTime _mondayOf(DateTime day) =>
    addCalendarDays(DateTime.utc(day.year, day.month, day.day), DateTime.monday - day.weekday);

/// The ISO year and number of the week [day] is in. Its Thursday decides the year.
({int year, int week}) isoWeekOf(DateTime day) {
  final thursday = addCalendarDays(_mondayOf(day), DateTime.thursday - DateTime.monday);
  return (
    year: thursday.year,
    week: calendarDaysBetween(DateTime.utc(thursday.year), thursday) ~/ DateTime.daysPerWeek + 1,
  );
}

/// The Monday of week [week] of the ISO year [year]; a [week] beyond the year's last runs into the next. 4 January is
/// always in week 1.
DateTime isoWeekFirstDay(int year, int week) =>
    addCalendarDays(_mondayOf(DateTime.utc(year, 1, 4)), (week - 1) * DateTime.daysPerWeek);

/// How many weeks the ISO year [year] has: 52 or 53. 28 December is always in the last one.
int isoWeeksIn(int year) => isoWeekOf(DateTime.utc(year, 12, 28)).week;
