// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:schedule_board_core/schedule_board_core.dart';

/// Paris in 2026, without a zone database: summer time from 29 March to 25 October, both at 01:00 UTC.
final class Paris implements BoardZone {
  const Paris();

  static final _summer = DateTime.utc(2026, 3, 29, 1), _winter = DateTime.utc(2026, 10, 25, 1);

  static int _offset(DateTime utc) => utc.isBefore(_summer) || !utc.isBefore(_winter) ? 60 : 120;

  @override
  WallTime wallOf(DateTime instant) {
    final utc = instant.toUtc();
    final wall = utc.add(Duration(minutes: _offset(utc)));
    return (day: Day.fromDate(wall), minute: wall.hour * 60 + wall.minute);
  }

  @override
  DateTime instantOf(Day day, int minute) {
    final wall = day.utcMidnight.add(Duration(minutes: minute));
    final summer = wall.subtract(const Duration(minutes: 120));
    return _offset(summer) == 120 ? summer : wall.subtract(const Duration(minutes: 60));
  }
}
