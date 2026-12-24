// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The clocks a board is read by: the business's own, whatever the device is set to, and on a person's own pages, which
// hold dates of several businesses, the device's.
import 'package:schedule_board/schedule_board.dart';

import '../../time/personal_day.dart';
import '../../time/wall_instant.dart';
import '../../time/workspace_calendar.dart';

/// The clock on the wall of a business.
final class BusinessZone implements BoardZone {
  const BusinessZone(this.calendar);

  final WorkspaceCalendar calendar;

  @override
  WallTime wallOf(DateTime instant) {
    final wall = calendar.wall(instant);
    return (day: Day.fromDate(wall), minute: wall.hour * 60 + wall.minute);
  }

  /// A time the clock leaps over is the one it leaps to, a time that comes twice its first; the board says which time it
  /// took, for it reads the instant back.
  @override
  DateTime instantOf(Day day, int minute) {
    final date = minute < minutesPerDay ? day : day + 1, rest = minute % minutesPerDay;
    return switch (resolveWallTime(calendar.location, date.year, date.month, date.dayOfMonth, rest ~/ 60, rest % 60)) {
      WallExact(:final instant) => instant,
      WallGap(:final forward) => forward,
      WallFold(:final first) => first,
    };
  }

  @override
  bool operator ==(Object other) => other is BusinessZone && other.calendar == calendar;

  @override
  int get hashCode => calendar.hashCode;
}

/// The clock of the device the person holds.
final class PersonalZone implements BoardZone {
  const PersonalZone();

  @override
  WallTime wallOf(DateTime instant) {
    final wall = deviceWall(instant);
    return (day: Day.fromDate(wall), minute: wall.hour * 60 + wall.minute);
  }

  @override
  DateTime instantOf(Day day, int minute) => DateTime(day.year, day.month, day.dayOfMonth, 0, minute);
}

/// A day of a board as the app's formats, forms and reads take one.
extension BoardDay on Day {
  DateTime get date => DateTime(year, month, dayOfMonth);
}

/// When the business of [calendar] is open, closures with their reason.
OpenHours openHoursOf(WorkspaceCalendar calendar) => OpenHours.same(
  calendar.openWeekdays,
  from: calendar.workHours.startMinutes,
  to: calendar.workHours.endMinutes,
  closures: {for (final closure in calendar.closures) Day.fromDate(closure.day): closure.reason},
);
