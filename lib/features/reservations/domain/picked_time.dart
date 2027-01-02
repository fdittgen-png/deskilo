// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/time/workspace_time.dart';

/// #1082 — the instant a member MEANT when they picked [time] on [day].
///
/// Every booking surface used to build `DateTime(day.year, day.month,
/// day.day, t.hour, t.minute)`: a bare, device-local instant, assigned
/// to fields that hold workspace `TZDateTime`s and compared against
/// `HalfDayWindows` values that are workspace-anchored. Workspace in
/// Paris, phone in New York: pick 10:00, and the tile re-renders as
/// 16:00 and the booking is made at 16:00 Paris.
///
/// A picked time is a WALL-CLOCK time, and the only wall clock a booking
/// may use is the space's — the server's `enforce_booking_rules` checks
/// canonical windows in it.
/// `domain/` is pure Dart (no Flutter), so this takes the components a
/// `TimeOfDay` carries rather than the widget type itself.
DateTime pickedInstantAt(DateTime day, int hour, int minute) =>
    WorkspaceTime.at(day.year, day.month, day.day, hour, minute);

/// The last moment at which a repeat may begin a booking: on the day [until] stands on, at the time of day [start] begins.
/// A repeat runs until a day, that day included, while the series is made by comparing instants: a day taken as its
/// midnight would leave out the booking of that day, and so would the proposed day once the start was moved later.
DateTime seriesLastStart(DateTime until, DateTime start) {
  final day = WorkspaceTime.dateOf(until), time = WorkspaceTime.wall(start);
  // what a wall clock does not show of the start, its seconds, still counts when instants are compared
  final withinMinute = Duration(microseconds: start.microsecondsSinceEpoch % Duration.microsecondsPerMinute);
  final onClock = WorkspaceTime.at(day.year, day.month, day.day, time.hour, time.minute).add(withinMinute);
  // The server steps by 24 hours: across the change to summer time its last booking begins an hour later on the clock,
  // and the later of the two moments keeps the last day on both ways of counting.
  final days = DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(time.year, time.month, time.day)).inDays;
  final stepped = start.add(Duration(hours: Duration.hoursPerDay * days));
  return stepped.isAfter(onClock) ? stepped : onClock;
}
