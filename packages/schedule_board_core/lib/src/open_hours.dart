// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'day.dart';
import 'zone.dart';

/// When a business, a room or a person can be booked: stretches of each weekday, and days closed whatever their weekday.
final class OpenHours {
  const OpenHours(this.byWeekday, {this.closures = const {}});

  /// The same stretch on each of [weekdays] (Monday 1 to Sunday 7).
  OpenHours.same(Iterable<int> weekdays, {required int from, required int to, this.closures = const {}})
    : byWeekday = {
        for (final weekday in weekdays) weekday: [(from: from, to: to)],
      };

  /// Open at every hour of every day.
  static final always = OpenHours.same(const [1, 2, 3, 4, 5, 6, 7], from: 0, to: minutesPerDay);

  final Map<int, List<MinuteSpan>> byWeekday;

  /// The closed days, each with its reason.
  final Map<Day, String> closures;

  List<MinuteSpan> on(Day day) => closures.containsKey(day) ? const [] : byWeekday[day.weekday] ?? const [];

  bool isOpenOn(Day day) => on(day).isNotEmpty;

  /// Whether one stretch of [day] holds [span] whole.
  bool covers(Day day, MinuteSpan span) => on(day).any((open) => open.from <= span.from && span.to <= open.to);

  /// What is closed within [shown] on [day], for the shaded parts of a board.
  List<MinuteSpan> closedWithin(Day day, MinuteSpan shown) => freeSpans([shown], on(day));
}

/// What remains of [open] once [busy] is taken out, in order, without a rest shorter than [atLeast] minutes.
List<MinuteSpan> freeSpans(Iterable<MinuteSpan> open, Iterable<MinuteSpan> busy, {int atLeast = 1}) {
  final taken = busy.toList()..sort((a, b) => a.from - b.from);
  final free = <MinuteSpan>[];
  for (final span in open) {
    var from = span.from;
    for (final b in taken) {
      if (b.to <= from || b.from >= span.to) continue;
      if (b.from - from >= atLeast) free.add((from: from, to: b.from));
      from = math.max(from, b.to);
    }
    if (span.to - from >= atLeast) free.add((from: from, to: span.to));
  }
  return free..sort((a, b) => a.from - b.from);
}
