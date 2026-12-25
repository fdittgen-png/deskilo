// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one place that loads the time-zone database. The complete list of the
// timezone package holds many zones a second time under an old name, which is
// about 0.8 MB of the web app's first download; the short list and a table of
// names answer the same.
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'old_zone_names.dart';

/// Loads every time zone the app knows, once: the short list, and each old name
/// beside the zone it stands for. An old name keeps itself as the name of its
/// clock, since the business stored it and the server compares it.
///
/// A second call does nothing. Loading again would replace the database, and
/// the device's own zone with it, for the whole app.
void loadTimeZones() {
  final database = tz.timeZoneDatabase;
  if (database.locations.containsKey(oldZoneNames.keys.last)) return;
  tzdata.initializeTimeZones();
  oldZoneNames.forEach((old, present) {
    final zone = database.get(present);
    database.add(tz.Location(old, zone.transitionAt, zone.transitionZone, zone.zones));
  });
}
