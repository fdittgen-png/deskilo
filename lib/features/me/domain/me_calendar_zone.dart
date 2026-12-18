// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5224 -- the person's calendar holds dates of businesses in several zones. It is ordered and laid out on the
// person's own clock; a date whose business keeps another clock also says its time there, so a booking at 13:00 in
// New York reads as such beside a 14:00 coffee in Paris. Pure Dart.
import 'package:timezone/timezone.dart' as tz;

import '../../../core/time/workspace_calendar.dart' show WorkspaceCalendarUnavailable, workspaceLocationOf;
import '../../../core/trace/trace_logger.dart';

/// A date's times on its business's own clock, and the place that clock is named after.
typedef MeSiteTime = ({DateTime from, DateTime? until, String place});

/// [at] (and [until]) on the clock of [timezone] when, at that instant, it differs from the device's; null when the
/// two agree, the zone is unknown or there is none (a meeting of no business).
MeSiteTime? meSiteTime(DateTime at, DateTime? until, String? timezone) {
  if (timezone == null || timezone.trim().isEmpty) return null;
  final tz.Location location;
  try {
    location = workspaceLocationOf(timezone);
  } on WorkspaceCalendarUnavailable catch (e, st) {
    // a business whose zone is unknown shows the person's clock alone, as before
    TraceLogger.instance.log(TraceLevel.debug, 'me', 'me_calendar_zone: unknown zone', error: e, stackTrace: st);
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
