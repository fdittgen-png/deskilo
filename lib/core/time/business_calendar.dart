// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- the active business's calendar for any feature, without importing
// the workspace: the composition root fills it from the business's captured
// context (lib/app/feature_sheets_wiring.dart). Until that context is read
// there is no business calendar, and the UTC reading stands in, as for the
// business day (business_day.dart): never the device's, so one record reads
// the same day and time on every device.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'business_day.dart';
import 'workspace_calendar.dart';

/// The active business's calendar; null until its context is read.
final businessCalendarProvider = Provider<WorkspaceCalendar?>((ref) => null);

/// [instant] on [calendar]'s wall clock (naive).
DateTime businessWallOf(WorkspaceCalendar? calendar, DateTime instant) {
  if (calendar != null) return calendar.wall(instant);
  final utc = instant.toUtc();
  return DateTime(utc.year, utc.month, utc.day, utc.hour, utc.minute, utc.second);
}

/// [instant]'s date on [calendar] (date-only).
DateTime businessDayOf(WorkspaceCalendar? calendar, DateTime instant) =>
    calendar?.dateOf(instant) ?? businessDateOf(instant, null);

/// [hour]:[minute] on [year]-[month]-[day] on [calendar]'s clock, as an instant.
DateTime businessAt(WorkspaceCalendar? calendar, int year, int month, int day, [int hour = 0, int minute = 0]) =>
    calendar?.at(year, month, day, hour, minute) ?? DateTime.utc(year, month, day, hour, minute);
