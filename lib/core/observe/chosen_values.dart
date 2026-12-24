// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A day, a period or a place a person chose: its category, which says how far
// away or how long, and its value for a listener that may keep values.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:deskilo_task_recording/step_values.dart';

/// A day chosen, as a date.
StepValues dayValues(DateTime day) => StepValues.of({
  'date': TextValue(isoDay(day)),
});

/// A period chosen, as its two instants (UTC, exact).
StepValues periodValues(DateTime start, DateTime end) => StepValues.of({
  'start': TextValue(start.toUtc().toIso8601String()),
  'end': TextValue(end.toUtc().toIso8601String()),
});

/// A resource chosen, by its name.
StepValues resourceValues(String name) =>
    name.isEmpty ? StepValues.none : StepValues.of({'resource': TextValue(name)});

/// Where [day] sits relative to [today], as a category. Both are dates
/// in the workspace's own calendar; the day itself is never recorded.
String dateRelation(DateTime day, DateTime today) {
  final d = DateTime.utc(day.year, day.month, day.day);
  final t = DateTime.utc(today.year, today.month, today.day);
  final days = d.difference(t).inDays;
  if (days < 0) return 'past';
  if (days == 0) return 'today';
  if (days == 1) return 'tomorrow';
  // Monday is 1, Sunday 7: the rest of this week.
  if (days <= DateTime.sunday - today.weekday) return 'later_this_week';
  return 'later';
}

/// The period a picked window is, as a category: a long window is the
/// full day, otherwise the half it starts in. [startHour] is the
/// workspace's wall-clock hour.
String periodOf({required int startHour, required Duration length}) {
  if (length >= const Duration(hours: 7)) return 'full_day';
  return startHour < 12 ? 'morning' : 'afternoon';
}
