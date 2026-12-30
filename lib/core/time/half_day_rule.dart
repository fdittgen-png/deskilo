// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How many half-days a day uses: a day is counted by the time booked on it. The server's rule (booking_days and
// day_half_days), held to it by the shared table test/fixtures/half_day_cases.json.
import 'dart:math' as math;

import 'package:timezone/timezone.dart' as tz;

import 'work_hours.dart';

/// The part of a booking that lies on one day, in time after midnight on the clock of the business.
typedef DayPart = ({DateTime day, Duration begins, Duration ends});

/// The rule of one business: its clock, its working hours and the first day the rule holds.
class HalfDayRule {
  const HalfDayRule({required this.location, required this.hours, required this.from});

  /// The first day of the rule where it holds from the beginning.
  static final DateTime sinceEver = DateTime(2000);

  /// The time zone of the business.
  final tz.Location location;

  /// Its working hours: where a day divides, and how long its halves are.
  final WorkHours hours;

  /// The first day that is counted by the time booked on it; null where the server does not know the rule yet.
  final DateTime? from;

  /// Whether [day] is counted by the time booked on it.
  bool _holdsOn(DateTime day) => from != null && !day.isBefore(from!);

  /// The booking from [start] to [end], cut to its days. Before the first day of the rule it counts on the day it begins
  /// only.
  List<DayPart> partsOf(DateTime start, DateTime end) {
    final from = tz.TZDateTime.from(start, location), until = tz.TZDateTime.from(end, location);
    final first = DateTime(from.year, from.month, from.day), last = DateTime(until.year, until.month, until.day);
    final parts = <DayPart>[];
    for (var day = first; !day.isAfter(last); day = DateTime(day.year, day.month, day.day + 1)) {
      final begins = day == first ? _clock(from) : Duration.zero;
      final ends = day == last ? _clock(until) : const Duration(hours: Duration.hoursPerDay);
      if (day != first && (ends == Duration.zero || !_holdsOn(day))) continue;
      parts.add((day: day, begins: begins, ends: ends));
    }
    return parts;
  }

  /// The half-days a day uses, from the [parts] of all bookings on it: two when bookings begin in both halves, or when
  /// they reach from one into the other and both the time booked and the time from the first begin to the last end are
  /// longer than the longer half; otherwise one.
  int halfDaysOf(Iterable<DayPart> parts) {
    if (parts.isEmpty) return 0;
    final boundary = Duration(minutes: hours.halfBoundaryMinutes);
    if (parts.every((p) => p.begins >= boundary)) return 1;
    if (parts.any((p) => p.begins >= boundary)) return 2;
    if (!_holdsOn(parts.first.day)) return 1;
    final first = parts.map((p) => p.begins).reduce((a, b) => a < b ? a : b);
    final last = parts.map((p) => p.ends).reduce((a, b) => a > b ? a : b);
    if (last <= boundary) return 1;
    // Two places at the same time are no more time than one, and an hour in the morning and one at noon are no day.
    final booked = parts.fold(Duration.zero, (sum, p) => sum + p.ends - p.begins);
    final longerHalf = Duration(
      minutes: math.max(
        hours.halfBoundaryMinutes - hours.startMinutes,
        hours.endMinutes - hours.halfBoundaryMinutes,
      ),
    );
    return booked > longerHalf && last - first > longerHalf ? 2 : 1;
  }

  /// The time [at] shows on the clock on the wall: a day of 23 or 25 hours is a day like the others.
  Duration _clock(tz.TZDateTime at) => Duration(
    hours: at.hour,
    minutes: at.minute,
    seconds: at.second,
    milliseconds: at.millisecond,
    microseconds: at.microsecond,
  );
}
