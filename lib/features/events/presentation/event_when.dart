// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When an event took place, as the events face and the pending decisions write it under its line.
import '../../../core/i18n/app_format.dart';
import '../../../core/time/calendar_days.dart';
import '../domain/workspace_event.dart';

/// When: the booked range when the event carries one, and when it was
/// raised.
String eventWhen(WorkspaceEvent event, AppFormat format, {required DateTime now}) {
  final start = event.payloadStart;
  final end = event.payloadEnd;
  final created = format.stamp(event.createdAt, now: now);
  if (start == null || end == null) return created;
  return '${_range(format, start, end)} · $created';
}

/// The time from [start] to [end]: the days alone where it takes whole ones, as a leave does, both days with their times
/// where it ends on a later one, else the day it is on with its times.
String _range(AppFormat format, DateTime start, DateTime end) {
  final shape = format.dates(DateShape.weekdayMonthDay), from = format.wall(start), to = format.wall(end);
  bool midnight(DateTime at) => at.hour == 0 && at.minute == 0;
  // what ends at midnight ends with the day before, and not on the next one
  final last = midnight(to) && end.isAfter(start) ? addCalendarDays(to, -1) : to;
  final first = shape.format(from), oneDay = calendarDaysBetween(from, last) <= 0;
  if (midnight(from) && midnight(to) && end.isAfter(start)) return oneDay ? first : '$first – ${shape.format(last)}';
  return oneDay
      ? '$first ${format.time(start)}–${format.time(end)}'
      : '$first ${format.time(start)} – ${shape.format(to)} ${format.time(end)}';
}
