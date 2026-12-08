// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4720 -- the app's mirror of the server's price units (1116 price_unit_known) and of how many of them a span holds
// and where a length of n of them ends (1118 price_units_in, price_unit_span_end). The server prices; the app shows the
// length a booker picks and its count before it asks. The two are pinned to the same case rows (pgTAP 720,
// price_units_test).
//
// Pure: it reads the zone and the rules it is given, never the device's and never a clock.
import 'package:timezone/timezone.dart' as tz;

import '../../../core/time/wall_instant.dart';

/// The longest span counted (the server's 3660 days), and the longest length chosen in one unit and in half days.
const priceUnitsLongestSpan = Duration(days: 3660);
const priceUnitsLongestLength = 1000;
const priceUnitsLongestHalfDays = 120;

/// How a price applies to what is used: the server's `price_unit_known`, one value each.
enum PriceUnit {
  session('session'),
  hour('hour'),
  halfDay('half_day'),
  day('day'),
  week('week'),
  month('month'),
  year('year'),
  flat('flat');

  const PriceUnit(this.wire);

  final String wire;

  /// The unit [wire] names, or null for one the server does not know.
  static PriceUnit? of(String? wire) {
    for (final u in values) {
      if (u.wire == wire) return u;
    }
    return null;
  }

  /// Whether a length of this unit can be picked (a flat price and a session have none).
  bool get hasLength => this != flat && this != session;
}

/// The booking rules a count reads: the granularity, where the half day turns, and how long a half day lasts when it is
/// counted in hours.
class PriceUnitRules {
  const PriceUnitRules({this.granularity, int? halfBoundaryMinutes, int? halfDayHours})
    : halfBoundaryMinutes = (halfBoundaryMinutes == null || halfBoundaryMinutes <= 0 || halfBoundaryMinutes >= 1440)
          ? 720
          : halfBoundaryMinutes,
      halfDayHours = (halfDayHours ?? 4) < 1 ? 1 : (halfDayHours ?? 4);

  /// The rules as the business stores them (`workspaces.booking_rules`).
  factory PriceUnitRules.fromJson(Map<String, Object?>? rules) => PriceUnitRules(
    granularity: rules?['granularity'] as String?,
    halfBoundaryMinutes: (rules?['half_boundary_minutes'] as num?)?.toInt(),
    halfDayHours: (rules?['half_day_hours'] as num?)?.toInt(),
  );

  final String? granularity;
  final int halfBoundaryMinutes;
  final int halfDayHours;

  bool get _inHours => granularity == 'hours';
  int get _halfMinutes => halfDayHours * 60;
}

/// How many [unit]s the span [from]–[to] holds in [location]: 0 for an empty span, null for a unit nobody knows or a
/// span longer than [priceUnitsLongestSpan].
int? priceUnitsIn(String unit, DateTime from, DateTime to, tz.Location location, PriceUnitRules rules) {
  final u = PriceUnit.of(unit);
  if (u == null) return null;
  if (!to.isAfter(from)) return 0;
  if (to.difference(from) > priceUnitsLongestSpan) return null;
  final s = _wall(from, location);
  final e = _wall(to, location);
  switch (u) {
    case PriceUnit.hour:
      final seconds = to.difference(from).inMicroseconds / Duration.microsecondsPerSecond;
      final n = (seconds / 3600).ceil();
      return n < 1 ? 1 : n;
    case PriceUnit.day:
      return _days(s, e).length;
    case PriceUnit.week:
      return (_days(s, e).length / 7).ceil();
    case PriceUnit.halfDay:
      return _halfDays(s, e, rules);
    case PriceUnit.month:
    case PriceUnit.year:
      var m = (e.year - s.year) * 12 + e.month - s.month;
      if (_addMonths(s, m).isBefore(e)) m++;
      if (m < 1) m = 1;
      return u == PriceUnit.month ? m : (m / 12).ceil();
    case PriceUnit.flat:
    case PriceUnit.session:
      return 1;
  }
}

/// Where a length of [n] [unit]s from [from] ends in [location]; null for a unit without a length, n below 1, or n
/// above [priceUnitsLongestLength] ([priceUnitsLongestHalfDays] for half days).
/// `priceUnitsIn(unit, from, priceUnitSpanEnd(unit, from, n)) == n`.
DateTime? priceUnitSpanEnd(String unit, DateTime from, int n, tz.Location location, PriceUnitRules rules) {
  final u = PriceUnit.of(unit);
  if (u == null || !u.hasLength || n < 1 || n > priceUnitsLongestLength) return null;
  if (u == PriceUnit.halfDay && n > priceUnitsLongestHalfDays) return null;
  final s = _wall(from, location);
  final d = DateTime.utc(s.year, s.month, s.day);
  switch (u) {
    case PriceUnit.hour:
      return from.add(Duration(hours: n));
    case PriceUnit.day:
      return _instant(DateTime.utc(d.year, d.month, d.day + n), location);
    case PriceUnit.week:
      return _instant(DateTime.utc(d.year, d.month, d.day + 7 * n), location);
    case PriceUnit.month:
      return _instant(_addMonths(s, n), location);
    case PriceUnit.year:
      return _instant(_addMonths(s, 12 * n), location);
    case PriceUnit.halfDay:
      return _halfDaySpanEnd(from, n, location, rules);
    case PriceUnit.flat:
    case PriceUnit.session:
      return null;
  }
}

/// Where [n] half days from [from] end: the count only grows at a candidate end (a slot boundary, or with the hours
/// granularity a half-day length), so the first candidate holding n is the end.
DateTime? _halfDaySpanEnd(DateTime from, int n, tz.Location location, PriceUnitRules rules) {
  final s = _wall(from, location);
  final candidates = <DateTime>[];
  // A day holds at most two half days: the end falls no earlier than (n - 1) / 2 days after the start's.
  for (var i = ((n - 1) ~/ 2 - 1).clamp(0, n); i <= n + 1; i++) {
    final d0 = DateTime.utc(s.year, s.month, s.day + i);
    for (final m in _halfDayCandidateMinutes(rules, i == 0 ? s.difference(d0).inMinutes : 0)) {
      if (m >= 1 && m <= 1440) candidates.add(_instant(d0.add(Duration(minutes: m)), location));
    }
  }
  candidates.sort();
  for (final c in candidates) {
    if (c.isAfter(from) && (priceUnitsIn(PriceUnit.halfDay.wire, from, c, location, rules) ?? 0) >= n) return c;
  }
  return null;
}

/// The minutes into a day at which a half-day count can grow: midnight, and the boundary or (with the hours
/// granularity) one and two half-day lengths after [offset], the start's minutes on its own day.
List<int> _halfDayCandidateMinutes(PriceUnitRules rules, int offset) => [
  1440,
  if (rules._inHours) ...[offset + rules._halfMinutes, offset + 2 * rules._halfMinutes] else rules.halfBoundaryMinutes,
];

/// The local wall time of [instant], as a UTC value (so its arithmetic is calendar arithmetic).
DateTime _wall(DateTime instant, tz.Location location) {
  final t = tz.TZDateTime.from(instant, location);
  return DateTime.utc(t.year, t.month, t.day, t.hour, t.minute, t.second, t.millisecond, t.microsecond);
}

/// The instant a local wall time names. A time the clocks skip reads with the offset from before the change, and a
/// time that happens twice as its second occurrence, as the server reads them.
DateTime _instant(DateTime wall, tz.Location location) {
  final r = resolveWallTime(location, wall.year, wall.month, wall.day, wall.hour, wall.minute);
  return switch (r) {
    WallExact(:final instant) => instant,
    WallGap(:final forward) => forward,
    WallFold(:final second) => second,
  }.toUtc();
}

/// The local dates the span touches (its last instant excluded).
List<DateTime> _days(DateTime s, DateTime e) {
  final last = e.subtract(const Duration(seconds: 1));
  final out = <DateTime>[];
  for (
    var d = DateTime.utc(s.year, s.month, s.day);
    !d.isAfter(DateTime.utc(last.year, last.month, last.day));
    d = DateTime.utc(d.year, d.month, d.day + 1)
  ) {
    out.add(d);
  }
  return out;
}

int _halfDays(DateTime s, DateTime e, PriceUnitRules rules) {
  var n = 0;
  for (final d0 in _days(s, e)) {
    final next = DateTime.utc(d0.year, d0.month, d0.day + 1);
    if (rules._inHours) {
      final a = s.isAfter(d0) ? s : d0;
      final b = e.isBefore(next) ? e : next;
      final slots = (b.difference(a).inSeconds / 60 / rules._halfMinutes).ceil();
      n += slots < 1 ? 1 : (slots > 2 ? 2 : slots);
    } else {
      final turn = d0.add(Duration(minutes: rules.halfBoundaryMinutes));
      if (s.isBefore(turn) && e.isAfter(d0)) n++;
      if (s.isBefore(next) && e.isAfter(turn)) n++;
    }
  }
  return n;
}

/// [wall] plus [months] calendar months; a day the month lacks falls on its last day.
DateTime _addMonths(DateTime wall, int months) {
  final total = wall.year * 12 + wall.month - 1 + months;
  final y = total ~/ 12;
  final m = total % 12 + 1;
  final lastDay = DateTime.utc(y, m + 1, 0).day;
  return DateTime.utc(
    y,
    m,
    wall.day > lastDay ? lastDay : wall.day,
    wall.hour,
    wall.minute,
    wall.second,
    wall.millisecond,
    wall.microsecond,
  );
}
