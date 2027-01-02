// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'day.dart';
import 'zone.dart';

/// When a business, a room or a person can be booked: stretches of each weekday, days that have stretches of their own,
/// and days closed whatever their weekday.
final class OpenHours {
  const OpenHours(this.byWeekday, {this.closures = const {}, this.dated = const {}});

  /// The same stretch on each of [weekdays] (Monday 1 to Sunday 7).
  OpenHours.same(Iterable<int> weekdays, {required int from, required int to, this.closures = const {}})
    : dated = const {},
      byWeekday = {
        for (final weekday in weekdays) weekday: [(from: from, to: to)],
      };

  /// Open whenever one of [each] is: what a board shows where its rows stand for all of them.
  factory OpenHours.ofAny(Iterable<OpenHours> each) {
    final closures = <Day, String>{
      for (final hours in each)
        for (final MapEntry(:key, :value) in hours.closures.entries)
          if (each.every((other) => other.closures.containsKey(key))) key: value,
    };
    return OpenHours(
      {
        for (final weekday in {for (final hours in each) ...hours.byWeekday.keys})
          weekday: joinedSpans([for (final hours in each) ...?hours.byWeekday[weekday]]),
      },
      closures: closures,
      dated: {
        for (final day in {
          for (final hours in each) ...hours.dated.keys,
          for (final hours in each) ...hours.closures.keys,
        })
          if (!closures.containsKey(day)) day: joinedSpans([for (final hours in each) ...hours.on(day)]),
      },
    );
  }

  /// Open at every hour of every day.
  static final always = OpenHours.same(const [1, 2, 3, 4, 5, 6, 7], from: 0, to: minutesPerDay);

  final Map<int, List<MinuteSpan>> byWeekday;

  /// The closed days, each with its reason.
  final Map<Day, String> closures;

  /// The days that have stretches of their own instead of those of their weekday; none for a day off.
  final Map<Day, List<MinuteSpan>> dated;

  List<MinuteSpan> on(Day day) =>
      closures.containsKey(day) ? const [] : dated[day] ?? byWeekday[day.weekday] ?? const [];

  bool isOpenOn(Day day) => on(day).isNotEmpty;

  /// Whether one stretch of [day] holds [span] whole.
  bool covers(Day day, MinuteSpan span) => on(day).any((open) => open.from <= span.from && span.to <= open.to);

  /// What is closed within [shown] on [day], for the shaded parts of a board.
  List<MinuteSpan> closedWithin(Day day, MinuteSpan shown) => freeSpans([shown], on(day));
}

/// [spans] in order, those that meet or touch as one.
List<MinuteSpan> joinedSpans(Iterable<MinuteSpan> spans) {
  final joined = <MinuteSpan>[];
  for (final span in spans.toList()..sort((a, b) => a.from - b.from)) {
    final last = joined.lastOrNull;
    if (last == null || span.from > last.to) {
      joined.add(span);
    } else {
      joined.last = (from: last.from, to: math.max(last.to, span.to));
    }
  }
  return joined;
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
