// SPDX-License-Identifier: AGPL-3.0-or-later
// #711 — latest_ALL, links included. The trimmed database dropped every
// zone tzdata 2022b turned into a link — Europe/Amsterdam, Luxembourg,
// Copenhagen, Stockholm, Oslo among them — so a workspace in any of
// those silently kept time on the device clock.
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;


import '../trace/trace_logger.dart';

/// The active workspace's wall clock. Day-based booking windows must
/// anchor to the WORKSPACE timezone — the server enforces canonical
/// windows in it — never to the device's: a Pacific-time laptop booking
/// a Paris workspace otherwise builds "full days" running 09:00–09:00
/// Paris time, which `enforce_booking_rules` rightly rejects.
///
/// Ambient by design: the `HalfDayWindows` builders travel as function
/// references through the booking surface, so threading a Location into
/// every call would churn all of it. The shell installs the active
/// workspace's zone on connect (and on profile switch); null — tests,
/// pre-connect boot — means device-local, preserving the co-located
/// behavior.
abstract final class WorkspaceTime {
  static tz.Location? _location;
  static bool _tzReady = false;

  /// Installs [timezoneName] (IANA) as the ambient workspace clock.
  /// Null or unknown names fall back to device-local.
  static void install(String? timezoneName) {
    if (timezoneName == null) {
      _location = null;
      return;
    }
    if (!_tzReady) {
      tzdata.initializeTimeZones();
      _tzReady = true;
    }
    try {
      _location = tz.getLocation(timezoneName);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'time',
        'unknown workspace timezone $timezoneName — using device-local',
        error: e,
        stackTrace: st,
      );
      _location = null;
    }
  }

  /// Back to device-local (tests).
  static void reset() => _location = null;

  /// The installed workspace zone's name; null on device-local (tests: a bundled test file must not leave one behind).
  static String? get installedName => _location?.name;

  /// [hour] o'clock on the calendar date [year]-[month]-[day], on the
  /// workspace clock. Overflowing [day] (e.g. day+1) normalizes through
  /// the constructors, keeping the maths DST-agnostic (wall-clock
  /// times, not fixed durations).
  static DateTime at(int year, int month, int day,
      [int hour = 0, int minute = 0]) {
    final location = _location;
    return location == null
        ? DateTime(year, month, day, hour, minute)
        : tz.TZDateTime(location, year, month, day, hour, minute);
  }

  /// The workspace-local hour of [instant] (walk-up half derivation).
  static int hourOf(DateTime instant) {
    final location = _location;
    return location == null
        ? instant.toLocal().hour
        : tz.TZDateTime.from(instant, location).hour;
  }

  /// Workspace-local minutes after midnight of [instant] — the working
  /// day's bounds are minute-granular (#446), a whole hour is not
  /// enough to place an instant against them.
  static int minutesOfDay(DateTime instant) {
    final location = _location;
    final local = location == null
        ? instant.toLocal()
        : tz.TZDateTime.from(instant, location);
    return local.hour * 60 + local.minute;
  }

  /// The instant as the WORKSPACE's naive wall-clock time (#490) — the
  /// anchor every day-grid position and time label must use: a device
  /// (or browser) in another timezone otherwise shifts every block by
  /// the tz delta while the stored data is perfectly correct.
  static DateTime wall(DateTime instant) {
    final location = _location;
    // Always convert THROUGH the location — a TZDateTime may sit in
    // package:timezone's default-UTC tz.local (#417) and must not be
    // trusted to already read in the workspace's clock.
    // No zone installed (tests, pre-connect boot): a zone-carrying value
    // reads in its own clock, a bare instant in the device's.
    final local = location == null
        ? (instant is tz.TZDateTime ? instant : instant.toLocal())
        : tz.TZDateTime.from(instant, location);
    return DateTime(local.year, local.month, local.day, local.hour,
        local.minute, local.second);
  }

  /// The workspace-local calendar date of [instant], as a plain
  /// date-only [DateTime] carrier.
  static DateTime dateOf(DateTime instant) {
    final location = _location;
    final local = location == null
        ? instant.toLocal()
        : tz.TZDateTime.from(instant, location);
    return DateTime(local.year, local.month, local.day);
  }
}
