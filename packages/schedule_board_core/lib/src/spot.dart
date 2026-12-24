// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'day.dart';
import 'item.dart';
import 'period.dart';
import 'zone.dart';

/// A place on a board: a day, a resource, and a minute where the board shows hours. Without a minute the cell stands for
/// the whole day, and what is moved there keeps its hour.
typedef Spot = ({Day day, int? minute, String? resourceId});

/// Turns the movements of a hand, a mouse or a key into placements. All times are read and written on the wall of the
/// board's zone, so nine o'clock stays nine o'clock on another day, whatever the clocks did in between.
final class PlacementMath {
  const PlacementMath(this.zone, this.options);

  final BoardZone zone;
  final BoardOptions options;

  /// [placement] carried from where it was [grabbed] to [over], its start on a step. Its resource changes with it unless
  /// [keepResource], its time unless [keepTime].
  Placement moved(Placement placement, Spot grabbed, Spot over, {bool keepResource = false, bool keepTime = false}) {
    final days = keepTime ? 0 : over.day.since(grabbed.day) * minutesPerDay;
    final wall = _minute(placement.start);
    var by = days;
    if (!keepTime && over.minute != null && grabbed.minute != null && !placement.allDay) {
      by = options.snap(wall + days + over.minute! - grabbed.minute!) - wall;
    }
    return _shifted(placement, by, resourceId: keepResource ? placement.resourceId : over.resourceId);
  }

  /// [placement] with its end, or its start, pulled from where it was [grabbed] to [over]. Among hours it goes to the hour
  /// under the hand, among days as many days further. It keeps at least one step, or one day.
  Placement resized(Placement placement, Spot grabbed, Spot over, {bool start = false}) {
    final from = _minute(placement.start), to = _minute(placement.end);
    final least = placement.allDay ? minutesPerDay : options.step;
    int pulled(int edge) => over.minute == null || placement.allDay
        ? edge + over.day.since(grabbed.day) * minutesPerDay
        : over.day.number * minutesPerDay + options.snap(over.minute!);
    return start
        ? placement.copyWith(start: _instant(math.min(pulled(from), to - least)))
        : placement.copyWith(end: _instant(math.max(pulled(to), from + least)));
  }

  /// A new placement at [spot], as long as usual; the whole day on a board without hours.
  Placement placed(Spot spot) {
    final minute = spot.minute;
    if (minute == null) return drawn(spot, spot);
    final low = options.snapDown(minute);
    return _onDay(spot, low, low + options.newItemMinutes);
  }

  /// A new placement drawn from [from] to [to], on the day and the resource it was begun on; on a board without hours, the
  /// days drawn over.
  Placement drawn(Spot from, Spot to) {
    if (from.minute == null || to.minute == null) {
      final back = to.day < from.day;
      return Placement(
        start: zone.instantOf(back ? to.day : from.day, 0),
        end: zone.instantOf((back ? from.day : to.day) + 1, 0),
        resourceId: from.resourceId,
        allDay: true,
      );
    }
    final low = options.snapDown(math.min(from.minute!, to.minute!));
    return _onDay(from, low, math.max(options.snap(math.max(from.minute!, to.minute!)), low + options.step));
  }

  Placement _onDay(Spot spot, int from, int to) => Placement(
    start: zone.instantOf(spot.day, from),
    end: zone.instantOf(spot.day, math.min(to, minutesPerDay)),
    resourceId: spot.resourceId,
  );

  /// [placement] one or more steps of time, or days, further; only its end moves when [endOnly].
  Placement nudged(Placement placement, {int steps = 0, int days = 0, bool endOnly = false}) {
    final by = days * minutesPerDay + (placement.allDay ? 0 : steps * options.step);
    if (!endOnly) return _shifted(placement, by, resourceId: placement.resourceId);
    final shortest = _minute(placement.start) + (placement.allDay ? minutesPerDay : options.step);
    return placement.copyWith(end: _instant(math.max(shortest, _minute(placement.end) + by)));
  }

  Placement _shifted(Placement placement, int by, {required String? resourceId}) => Placement(
    start: _instant(_minute(placement.start) + by),
    end: _instant(_minute(placement.end) + by),
    resourceId: resourceId,
    allDay: placement.allDay,
  );

  /// Minutes on the wall since the first day of the count.
  int _minute(DateTime instant) {
    final wall = zone.wallOf(instant);
    return wall.day.number * minutesPerDay + wall.minute;
  }

  DateTime _instant(int minute) => zone.instantOf(Day((minute / minutesPerDay).floor()), minute % minutesPerDay);
}
