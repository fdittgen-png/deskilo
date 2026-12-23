// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When a place is rented out, as the form asks it: a day of the business's calendar, from a time of its clock, until a
// time of the same day or for a length. Pure: it reads the zone and the rules it is given, never the device's.
import 'package:timezone/timezone.dart' as tz;

import '../../../core/time/wall_instant.dart';
import '../../money/domain/price_units.dart';

/// Why a time cannot be rented as it stands.
enum RentOutTimeProblem { noDay, pastDay, endNotAfterStart, length }

/// The time of a rental while it is being chosen.
class RentOutTime {
  RentOutTime({required this.day, required this.startMinute, required this.endMinute});

  /// The time from [start] to [end], as the clock of [location] reads both; an end on a later day is that day's midnight.
  factory RentOutTime.of(DateTime start, DateTime end, tz.Location location) {
    final from = tz.TZDateTime.from(start, location);
    final to = tz.TZDateTime.from(end, location);
    final sameDay = (to.year, to.month, to.day) == (from.year, from.month, from.day);
    return RentOutTime(
      day: DateTime(from.year, from.month, from.day),
      startMinute: _minuteOf(from),
      endMinute: sameDay ? _minuteOf(to) : _midnight,
    );
  }

  /// The hour that begins after [now] on the clock of [location].
  factory RentOutTime.nextHour(DateTime now, tz.Location location) {
    final at = tz.TZDateTime.from(now, location);
    final start = tz.TZDateTime(location, at.year, at.month, at.day, at.hour + 1);
    return RentOutTime.of(start, tz.TZDateTime(location, at.year, at.month, at.day, at.hour + 2), location);
  }

  static const _midnight = 0;

  static int _minuteOf(DateTime wall) => wall.hour * Duration.minutesPerHour + wall.minute;

  /// The day it starts on, date-only; null while the field holds none.
  DateTime? day;

  /// Whether the field refused the day typed because it lies before today; [day] is null then.
  bool dayPassed = false;
  int startMinute;

  /// The minute of the day it ends at while no length is chosen; midnight is the end of that day, not its start.
  int endMinute;

  /// The unit of the length chosen; null: until [endMinute].
  PriceUnit? unit;

  /// How many of [unit]; null while none is typed.
  int? units = 1;

  /// The first instant rented, or null without a day.
  DateTime? start(tz.Location location) => switch (day) {
    final day? => _instant(location, day, startMinute),
    null => null,
  };

  /// Where the rental ends by the business's clock and [rules], or null while the day or the length is missing.
  DateTime? end(tz.Location location, PriceUnitRules rules) {
    final day = this.day;
    if (day == null) return null;
    final unit = this.unit;
    if (unit == null) {
      return _instant(location, day, endMinute == _midnight ? Duration.minutesPerDay : endMinute);
    }
    return switch (units) {
      final n? => priceUnitSpanEnd(unit.wire, _instant(location, day, startMinute), n, location, rules),
      null => null,
    };
  }

  /// What is wrong with it, or null; [today] is the business's day, null when its calendar is not known.
  RentOutTimeProblem? problem(tz.Location location, PriceUnitRules rules, {required DateTime? today}) {
    final day = this.day;
    if (day == null) return dayPassed ? RentOutTimeProblem.pastDay : RentOutTimeProblem.noDay;
    if (today != null && day.isBefore(today)) return RentOutTimeProblem.pastDay;
    final end = this.end(location, rules);
    if (end == null) return RentOutTimeProblem.length;
    return end.isAfter(start(location)!) ? null : RentOutTimeProblem.endNotAfterStart;
  }

  /// The instant [minute] of [day] names. A time the clocks skip is read an hour on, one that happens twice as its second
  /// occurrence: the server reads the end of a length the same way.
  static DateTime _instant(tz.Location location, DateTime day, int minute) {
    final read = resolveWallTime(
      location,
      day.year,
      day.month,
      day.day,
      minute ~/ Duration.minutesPerHour,
      minute % Duration.minutesPerHour,
    );
    return switch (read) {
      WallExact(:final instant) => instant,
      WallGap(:final forward) => forward,
      WallFold(:final second) => second,
    }.toUtc();
  }
}
