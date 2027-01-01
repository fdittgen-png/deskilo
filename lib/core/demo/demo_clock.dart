// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2327 — the demo's clock is the space's clock.
//
// The demo space keeps Europe/Paris and the app shows bookings on the
// workspace clock, but the seeds used to build wall-clock hours on the
// DEVICE clock: a visitor on US Pacific time saw Bruno's afternoon as
// 22:00–03:00 and "now" at 19:00, after closing. Every seeded instant
// that names an hour goes through [demoAt], and the demo's "now" is
// 10:00 in Paris on the fixture day, whatever the device's zone.
import 'package:timezone/timezone.dart' as tz;

import '../time/zone_database.dart';
import '../trace/trace_logger.dart';
import 'data/fixture_clock.dart';

/// The demo space's IANA zone (its workspace row says the same).
const _demoTimezone = 'Europe/Paris';

tz.Location? _zone;

tz.Location get _demoZone {
  final zone = _zone;
  if (zone != null) return zone;
  loadTimeZones();
  return _zone = tz.getLocation(_demoTimezone);
}

/// [hour]:[minute] on [year]-[month]-[day] in the demo space, as a UTC
/// instant — the shape a server row has. Overflowing [day] normalizes.
DateTime demoAt(int year, int month, int day, [int hour = 0, int minute = 0]) =>
    _instantOf(tz.TZDateTime(_demoZone, year, month, day, hour, minute));

/// The instant at which the clocks in [zone] show [minute] minutes after midnight on [day]; those of the demo space without
/// a [zone].
DateTime demoClockAt(DateTime day, int minute, {tz.Location? zone}) =>
    _instantOf(tz.TZDateTime(zone ?? _demoZone, day.year, day.month, day.day, minute ~/ 60, minute % 60));

DateTime _instantOf(tz.TZDateTime wall) =>
    DateTime.fromMillisecondsSinceEpoch(wall.millisecondsSinceEpoch, isUtc: true);

/// The demo space's calendar date of [instant], as a plain date.
DateTime demoDateOf(DateTime instant) {
  final wall = tz.TZDateTime.from(instant, _demoZone);
  return DateTime(wall.year, wall.month, wall.day);
}

/// The instant the demo believes it is: [kTestNow]'s date and hour, read
/// on the demo space's clock rather than the device's.
DateTime get demoSeedNow =>
    demoAt(kTestNow.year, kTestNow.month, kTestNow.day, kTestNow.hour);

/// #3797 — [instant] on the wall clock of [timezone] (IANA), as a plain date
/// and time: what the server reads as `now() at time zone` the workspace's
/// own zone, so each space's "today" and month are its own. A zone the
/// database does not know reads the instant in UTC.
DateTime _wallClock(DateTime instant, String timezone) {
  final wall = tz.TZDateTime.from(instant, _zoneNamed(timezone));
  return DateTime(
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
  );
}

/// [instant] on the wall clock of [timezone], or [instant] as it is when no
/// zone is named (a test that builds a figure without a space).
DateTime demoWallClockOr(DateTime instant, String? timezone) =>
    timezone == null ? instant : _wallClock(instant, timezone);

tz.Location _zoneNamed(String name) {
  // Reading the demo space's zone loads the zone database once.
  final paris = _demoZone;
  if (name == paris.name) return paris;
  try {
    return tz.getLocation(name);
  } on tz.LocationNotFoundException catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'demo', 'demo_clock: LocationNotFoundException handled', error: e, stackTrace: st);
    return tz.UTC;
  }
}
