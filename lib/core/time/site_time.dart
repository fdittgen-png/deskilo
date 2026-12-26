// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time at a business that keeps another clock than the person's device. A page of the person is ordered and laid out
// on the person's own clock; what happens at a business elsewhere also says its time there, so a class at 13:00 in New
// York reads as such beside a 14:00 coffee in Paris. Pure Dart.
import 'package:timezone/timezone.dart' as tz;

import '../trace/trace_logger.dart';
import 'workspace_calendar.dart' show WorkspaceCalendarUnavailable, workspaceLocationOf;

/// A date's times on its business's own clock, and the place that clock is named after.
typedef SiteTime = ({DateTime from, DateTime? until, String place});

/// [at] (and [until]) on the clock of [timezone] when, at that instant, it differs from the device's; null when the
/// two agree, the zone is unknown or there is none (a meeting of no business).
SiteTime? siteTimeOf(DateTime at, DateTime? until, String? timezone) {
  if (timezone == null || timezone.trim().isEmpty) return null;
  final tz.Location location;
  try {
    location = workspaceLocationOf(timezone);
  } on WorkspaceCalendarUnavailable catch (e, st) {
    // a business whose zone is unknown shows the person's clock alone, as before
    TraceLogger.instance.log(TraceLevel.debug, 'time', 'site_time: unknown zone', error: e, stackTrace: st);
    return null;
  }
  final site = tz.TZDateTime.from(at, location);
  final device = DateTime.fromMicrosecondsSinceEpoch(at.microsecondsSinceEpoch);
  if (site.timeZoneOffset == device.timeZoneOffset) return null;
  DateTime wall(DateTime t) => DateTime(t.year, t.month, t.day, t.hour, t.minute);
  return (
    from: wall(site),
    until: until == null ? null : wall(tz.TZDateTime.from(until, location)),
    place: _placeOfZone(timezone),
  );
}

/// The place an IANA zone is named after: `America/New_York` reads `New York`.
String _placeOfZone(String timezone) => timezone.split('/').last.replaceAll('_', ' ');
