// SPDX-License-Identifier: AGPL-3.0-or-later
import 'day.dart';
import 'item.dart';

/// A reading of the clock on the wall: a day and the minutes since its midnight.
typedef WallTime = ({Day day, int minute});

/// Minutes of one day, [from] included and [to] excluded; 1440 is the end of the day.
typedef MinuteSpan = ({int from, int to});

/// The minutes of a day on the wall.
const minutesPerDay = 24 * 60;

/// The clock a board is read by. The host supplies the one of its business, so a board never depends on the time zone of
/// the device it is shown on.
abstract interface class BoardZone {
  /// What the wall shows at [instant].
  WallTime wallOf(DateTime instant);

  /// The instant at which the wall shows [minute] of [day]; [minute] may be 1440, the next midnight.
  DateTime instantOf(Day day, int minute);
}

/// A board read in UTC: for tests, and for a host without a zone.
final class UtcZone implements BoardZone {
  const UtcZone();

  @override
  WallTime wallOf(DateTime instant) {
    final utc = instant.toUtc();
    return (day: Day.fromDate(utc), minute: utc.hour * 60 + utc.minute);
  }

  @override
  DateTime instantOf(Day day, int minute) => day.utcMidnight.add(Duration(minutes: minute));
}

/// The part of `[start, end)` that lies on [day], or null when none does. An item that ends at midnight is not on the day
/// that begins there. When the clock goes back within the item, its real length is kept, so it is never drawn upside down.
MinuteSpan? minutesOn(Day day, DateTime start, DateTime end, BoardZone zone) {
  final a = zone.wallOf(start), b = zone.wallOf(end);
  if (a.day > day || b.day < day) return null;
  final from = a.day < day ? 0 : a.minute;
  var to = b.day > day ? minutesPerDay : b.minute;
  if (a.day == b.day && to <= from) to = from + end.difference(start).inMinutes;
  if (to <= from) return a.day == day && start == end ? (from: from, to: from) : null;
  return (from: from, to: to.clamp(from, minutesPerDay));
}

/// The times on the wall at which [placement] begins and ends. The midnight that ends it reads as the end of its day; a
/// moment has one time.
MinuteSpan wallTimes(Placement placement, BoardZone zone) {
  final from = zone.wallOf(placement.start).minute, to = zone.wallOf(placement.end).minute;
  return (from: from, to: to == 0 && !placement.isMoment ? minutesPerDay : to);
}

/// The days `[start, end)` touches.
DayRange daysOf(DateTime start, DateTime end, BoardZone zone) {
  final first = zone.wallOf(start).day;
  final until = zone.wallOf(end);
  final last = until.minute == 0 ? until.day - 1 : until.day;
  return DayRange(first, last < first ? first : last);
}
