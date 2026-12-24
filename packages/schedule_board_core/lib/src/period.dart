// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'day.dart';
import 'item.dart';
import 'zone.dart';

/// How much time a board shows at once.
enum BoardPeriod { day, threeDays, week, month }

/// How it shows it: time running down with the days side by side, one row for each resource, or a list.
enum BoardForm { times, resources, list }

/// What a business sets once for its boards.
final class BoardOptions {
  const BoardOptions({
    this.firstWeekday = DateTime.monday,
    this.weekdays = const {1, 2, 3, 4, 5, 6, 7},
    this.shown = const (from: 7 * 60, to: 21 * 60),
    this.step = 15,
    this.newItemMinutes = 60,
    this.editable = true,
    this.creates = true,
  });

  final int firstWeekday;

  /// The weekdays a week shows at least; an item that stands on others only brings them back, so nothing is hidden. A day
  /// view shows any day.
  final Set<int> weekdays;

  /// The hours a day shows at least; an item outside them widens the day, so nothing is hidden.
  final MinuteSpan shown;

  /// The minutes a dragged item jumps by.
  final int step;

  /// The length of an item made with one tap.
  final int newItemMinutes;

  /// Whether items are changed on the board itself, and whether free time is taken for new ones.
  final bool editable;
  final bool creates;

  /// The same board for a person who may do more, or less.
  BoardOptions copyWith({Set<int>? weekdays, bool? editable, bool? creates}) => BoardOptions(
    firstWeekday: firstWeekday,
    weekdays: weekdays ?? this.weekdays,
    shown: shown,
    step: step,
    newItemMinutes: newItemMinutes,
    editable: editable ?? this.editable,
    creates: creates ?? this.creates,
  );

  int snap(num minute) => (minute / step).round() * step;

  int snapDown(num minute) => (minute / step).floor() * step;
}

/// The days a board shows around [anchor], and the way to the ones before and after.
extension BoardPeriodDays on BoardPeriod {
  DayRange rangeOf(Day anchor, {int firstWeekday = DateTime.monday}) => switch (this) {
    BoardPeriod.day => DayRange.single(anchor),
    BoardPeriod.threeDays => DayRange(anchor, anchor + 2),
    BoardPeriod.week => DayRange(anchor.startOfWeek(firstWeekday), anchor.startOfWeek(firstWeekday) + 6),
    BoardPeriod.month => DayRange(anchor.firstOfMonth, anchor.lastOfMonth),
  };

  Day step(Day anchor, int by) => switch (this) {
    BoardPeriod.day => anchor + by,
    BoardPeriod.threeDays => anchor + 3 * by,
    BoardPeriod.week => anchor + 7 * by,
    BoardPeriod.month => anchor.addMonths(by),
  };
}

/// The whole weeks a month grid shows for the month of [anchor].
List<DayRange> monthWeeks(Day anchor, {int firstWeekday = DateTime.monday}) {
  final last = anchor.lastOfMonth;
  return [
    for (var first = anchor.firstOfMonth.startOfWeek(firstWeekday); first <= last; first = first + 7)
      DayRange(first, first + 6),
  ];
}

/// The weekdays to draw in [days]: those of [options], and any other on which something stands that would be seen nowhere.
Set<int> weekdaysFor(DayRange days, Iterable<Placement> placements, BoardOptions options, BoardZone zone) {
  final shown = {...options.weekdays};
  if (shown.length == DateTime.daysPerWeek) return shown;
  for (final placement in placements) {
    final taken = daysOf(placement.start, placement.end, zone);
    final weekdays = [
      for (final day in days.days)
        if (taken.contains(day)) day.weekday,
    ];
    if (!weekdays.any(options.weekdays.contains)) shown.addAll(weekdays);
  }
  return shown;
}

/// The hours to draw for [days]: those of [options], widened to whole hours by whatever lies outside them.
MinuteSpan hoursFor(Iterable<Day> days, Iterable<Placement> placements, BoardOptions options, BoardZone zone) {
  var (:from, :to) = options.shown;
  for (final placement in placements) {
    if (placement.allDay) continue;
    for (final day in days) {
      final span = minutesOn(day, placement.start, placement.end, zone);
      if (span == null) continue;
      from = math.min(from, span.from ~/ 60 * 60);
      to = math.max(to, (span.to / 60).ceil() * 60);
    }
  }
  return (from: from, to: math.min(to, minutesPerDay));
}
