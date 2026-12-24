// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The clock a board of a person's own pages is read by. They hold dates of several businesses, so it is the device's.
import 'package:schedule_board/schedule_board.dart';

import '../../time/personal_day.dart';

/// The clock of the device the person holds.
final class PersonalZone implements BoardZone {
  const PersonalZone();

  @override
  WallTime wallOf(DateTime instant) {
    final wall = deviceWall(instant);
    return (day: Day.fromDate(wall), minute: wall.hour * 60 + wall.minute);
  }

  @override
  DateTime instantOf(Day day, int minute) => DateTime(day.year, day.month, day.dayOfMonth, 0, minute);
}

/// A day of a board as the app's formats, forms and reads take one.
extension BoardDay on Day {
  DateTime get date => DateTime(year, month, dayOfMonth);
}
