// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app loads the short time-zone list and a table of old names. What the
// complete list of the package answers is what the app must answer.
import 'package:deskilo/core/i18n/time_zones.dart';
import 'package:deskilo/core/time/old_zone_names.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/time/zone_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as complete;
import 'package:timezone/timezone.dart' as tz;

/// All a zone is, but for its name.
String _clockOf(tz.Location zone) => [
  zone.transitionAt.join(','),
  zone.transitionZone.join(','),
  for (final z in zone.zones) '${z.abbreviation} ${z.offset} ${z.isDst}',
].join('|');

/// Every name of the complete list, with its clock.
Map<String, String> _completeList() {
  complete.initializeTimeZones();
  return tz.timeZoneDatabase.locations.map((name, zone) => MapEntry(name, _clockOf(zone)));
}

/// What the app loads into an empty database.
Map<String, tz.Location> _appList() {
  tz.timeZoneDatabase.clear();
  loadTimeZones();
  return tz.timeZoneDatabase.locations;
}

void main() {
  tearDown(complete.initializeTimeZones);

  test('every zone of the complete list is found by its name, with the same clock', () {
    final all = _completeList();
    final ours = _appList();
    expect(ours.keys.toSet(), all.keys.toSet());
    expect({
      for (final name in all.keys)
        if (_clockOf(ours[name]!) != all[name]) name: oldZoneNames[name],
    }, isEmpty, reason: 'the table names another zone than the one meant');
  });

  test('every zone the app offers is in the short list, by its own name or by today\'s', () {
    final short = _appList().keys.toSet().difference(oldZoneNames.keys.toSet());
    expect(TimeZones.all.where((name) => !short.contains(oldZoneNames[name] ?? name)), isEmpty);
    expect(TimeZones.all, containsAll(['Europe/Paris', 'Europe/Amsterdam', 'Europe/Luxembourg', 'Asia/Kolkata']));
  });

  test('Asia/Calcutta answers as Asia/Kolkata, and stays the name the business stored', () {
    _appList();
    for (final instant in [DateTime.utc(1944, 6), DateTime.utc(1970), DateTime.utc(2026, 7, 1, 12)]) {
      expect(
        tz.TZDateTime.from(instant, tz.getLocation('Asia/Calcutta')).timeZoneOffset,
        tz.TZDateTime.from(instant, tz.getLocation('Asia/Kolkata')).timeZoneOffset,
      );
    }
    addTearDown(WorkspaceTime.reset);
    WorkspaceTime.install('Asia/Calcutta');
    expect(WorkspaceTime.installedName, 'Asia/Calcutta');
  });

  test('loading a second time keeps the database and the zone of the device', () {
    final paris = _appList()['Europe/Paris']!;
    tz.setLocalLocation(paris);
    loadTimeZones();
    expect(tz.local, same(paris));
    expect(tz.getLocation('Europe/Paris'), same(paris));
  });
}
