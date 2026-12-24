// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3626 (desk M7) — a position in a grid becomes an instant through the
// business's zone, and the two days a calendar cannot hide are explicit: the
// hour that does not exist (29 March 2026 in Paris, 02:30) and the hour that
// happens twice (25 October 2026, 02:30).
import 'package:deskilo/core/time/wall_instant.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  late tz.Location paris;
  late tz.Location newYork;

  setUpAll(() {
    tzdata.initializeTimeZones();
    paris = tz.getLocation('Europe/Paris');
    newYork = tz.getLocation('America/New_York');
  });

  group('resolveWallTime', () {
    test('an ordinary wall time names one instant', () {
      final r = resolveWallTime(paris, 2026, 11, 12, 9, 30);
      expect(r, isA<WallExact>());
      expect((r as WallExact).instant.toUtc(), DateTime.utc(2026, 11, 12, 8, 30));
    });

    test('the hour the clocks skip does not exist: nothing is chosen', () {
      final r = resolveWallTime(paris, 2026, 3, 29, 2, 30);
      expect(r, isA<WallGap>());
      final gap = r as WallGap;
      // Read with the winter offset it is 03:30 summer time; with the summer
      // offset, 01:30 winter time. Both are offered, neither is picked.
      expect(gap.forward.toUtc(), DateTime.utc(2026, 3, 29, 1, 30));
      expect(gap.backward.toUtc(), DateTime.utc(2026, 3, 29, 0, 30));
    });

    test('the hour the clocks repeat names two real instants', () {
      final r = resolveWallTime(paris, 2026, 10, 25, 2, 30);
      expect(r, isA<WallFold>());
      final fold = r as WallFold;
      expect(fold.first.toUtc(), DateTime.utc(2026, 10, 25, 0, 30));
      expect(fold.second.toUtc(), DateTime.utc(2026, 10, 25, 1, 30));
    });

    test('the zone is the one given, not the device\'s', () {
      // 02:30 on 8 March 2026 does not exist in New York either; in Paris it
      // is an ordinary night.
      expect(resolveWallTime(newYork, 2026, 3, 8, 2, 30), isA<WallGap>());
      expect(resolveWallTime(paris, 2026, 3, 8, 2, 30), isA<WallExact>());
    });

    test('the minutes either side of a change are exact', () {
      expect(resolveWallTime(paris, 2026, 3, 29, 1, 59), isA<WallExact>());
      expect(resolveWallTime(paris, 2026, 3, 29, 3), isA<WallExact>());
      expect(resolveWallTime(paris, 2026, 10, 25, 1, 59), isA<WallExact>());
      expect(resolveWallTime(paris, 2026, 10, 25, 3), isA<WallExact>());
    });
  });
}
