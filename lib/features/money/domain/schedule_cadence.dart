// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5217 -- how often a recurring expense repeats and how many times, as a person types them. A typed "3x" or "2.5"
// was read as "every period" or as "no limit"; here each entry is read exactly or refused with its reason, the form
// and the command both ask the same rules, and the first due dates are worked out as the server will space them
// (each date is the anchor day plus so many intervals, a day a short month does not have falls on its last day).
import 'expense_schedule.dart';

/// The largest interval a schedule takes (0141: `every between 1 and 365`).
const scheduleEveryMax = 365;

/// The largest number of repetitions a schedule takes (0141: `repeat_count between 1 and 500`).
const scheduleRepeatMax = 500;

/// Why a typed number is not taken.
enum CadenceProblem {
  /// Nothing typed where a number is needed.
  missing,

  /// Not a whole number: a fraction, a letter, a separator.
  notWhole,

  /// A whole number outside its bounds: zero, negative, or above the largest.
  outOfRange,
}

/// A typed number read: its value, or why it is not taken. Both null: left blank on purpose.
typedef CadenceNumber = ({int? value, CadenceProblem? problem});

/// Spaces a person or a paste may put between digits (a space, a no-break space, a narrow no-break space).
final _grouping = RegExp('[\\s  ]');
final _whole = RegExp(r'^[+-]?[0-9]+$');

/// The interval: required, a whole number from 1 to [scheduleEveryMax].
CadenceNumber readScheduleEvery(String text) => _read(text, max: scheduleEveryMax, blankAllowed: false);

/// The number of repetitions: blank on purpose repeats until the end date (or until ended); otherwise a whole
/// number from 1 to [scheduleRepeatMax].
CadenceNumber readScheduleRepeat(String text) => _read(text, max: scheduleRepeatMax, blankAllowed: true);

CadenceNumber _read(String text, {required int max, required bool blankAllowed}) {
  final bare = text.replaceAll(_grouping, '');
  if (bare.isEmpty) {
    return blankAllowed ? (value: null, problem: null) : (value: null, problem: CadenceProblem.missing);
  }
  // "2,5", "2.5", "1.000", "3x": never a whole count, never rounded or cut to its digits
  if (!_whole.hasMatch(bare)) return (value: null, problem: CadenceProblem.notWhole);
  if (bare.startsWith('-')) return (value: null, problem: CadenceProblem.outOfRange);
  final digits = bare.replaceFirst('+', '').replaceFirst(RegExp(r'^0+(?=[0-9])'), '');
  // more digits than any bound has: out of range, before an integer could overflow
  if (digits.length > '$max'.length) return (value: null, problem: CadenceProblem.outOfRange);
  final value = int.parse(digits);
  return value < 1 || value > max
      ? (value: null, problem: CadenceProblem.outOfRange)
      : (value: value, problem: null);
}

/// Whether [every] and [repeatCount] are a cadence the server takes: what the command checks before it writes.
bool isScheduleCadence({required int every, int? repeatCount}) =>
    every >= 1 &&
    every <= scheduleEveryMax &&
    (repeatCount == null || (repeatCount >= 1 && repeatCount <= scheduleRepeatMax));

/// The [k]-th due date (from 0) of a rhythm anchored on [anchor], as the server's `expense_schedule_due` works it out:
/// counted from the anchor each time, so the 31st comes back after a short month.
DateTime scheduleDueOn({required DateTime anchor, required ScheduleUnit unit, required int every, required int k}) =>
    switch (unit) {
      ScheduleUnit.day => DateTime(anchor.year, anchor.month, anchor.day + k * every),
      ScheduleUnit.week => DateTime(anchor.year, anchor.month, anchor.day + 7 * k * every),
      ScheduleUnit.month => _plusMonths(anchor, k * every),
      ScheduleUnit.year => _plusMonths(anchor, 12 * k * every),
    };

/// The first k whose due date is on or after [from], as the server's `expense_schedule_index`.
int scheduleIndexOn({
  required DateTime anchor,
  required ScheduleUnit unit,
  required int every,
  required DateTime from,
}) {
  final months = (from.year - anchor.year) * 12 + from.month - anchor.month;
  final days = DateTime.utc(from.year, from.month, from.day)
      .difference(DateTime.utc(anchor.year, anchor.month, anchor.day))
      .inDays;
  // never later than the answer; the loop steps over the date or two it may be early
  var k = switch (unit) {
    ScheduleUnit.day => days ~/ every,
    ScheduleUnit.week => days ~/ (7 * every),
    ScheduleUnit.month => months ~/ every,
    ScheduleUnit.year => months ~/ (12 * every),
  };
  if (k < 0) k = 0;
  final day = DateTime(from.year, from.month, from.day);
  while (scheduleDueOn(anchor: anchor, unit: unit, every: every, k: k).isBefore(day)) {
    k++;
  }
  return k;
}

/// The first [count] due dates from [startsOn], every [every] [unit], stopping after [repeatCount] dates or after
/// [endsOn] when either is set: as the server's sweep spaces them.
List<DateTime> scheduleFirstDates({
  required DateTime startsOn,
  required ScheduleUnit unit,
  required int every,
  int? repeatCount,
  DateTime? endsOn,
  int count = 3,
}) {
  final dates = <DateTime>[];
  final last = endsOn == null ? null : DateTime(endsOn.year, endsOn.month, endsOn.day);
  while (dates.length < count) {
    if (repeatCount != null && dates.length >= repeatCount) break;
    final due = scheduleDueOn(anchor: startsOn, unit: unit, every: every, k: dates.length);
    if (last != null && due.isAfter(last)) break;
    dates.add(due);
  }
  return dates;
}

/// What a rhythm is made of: its first day, its interval, and what stops it.
typedef ScheduleRhythm = ({DateTime startsOn, ScheduleUnit unit, int every, int? repeatCount, DateTime? endsOn});

/// Periods that are due already: how many, the first and the last of them.
typedef PastPeriods = ({int count, DateTime first, DateTime last});

/// The periods of [rhythm] up to and with [today], which a contract of the business is written with when it is saved;
/// null when none is due yet.
PastPeriods? schedulePastPeriods(ScheduleRhythm rhythm, {required DateTime today}) {
  final count = _periodsUntil(rhythm, today);
  return count < 1 ? null : (count: count, first: _dueOf(rhythm, 0), last: _dueOf(rhythm, count - 1));
}

/// The first [count] due dates of [rhythm] later than [today]; fewer when it stops before.
List<DateTime> scheduleDatesAfter(ScheduleRhythm rhythm, {required DateTime today, int count = 3}) {
  final from = _periodsUntil(rhythm, today);
  final left = [for (var k = from; k < from + count; k++) if (rhythm.repeatCount == null || k < rhythm.repeatCount!) _dueOf(rhythm, k)];
  final last = rhythm.endsOn;
  return [for (final due in left) if (last == null || !due.isAfter(last)) due];
}

/// How many periods of [rhythm] are due up to and with [day].
int _periodsUntil(ScheduleRhythm rhythm, DateTime day) {
  final (:startsOn, :unit, :every, :repeatCount, :endsOn) = rhythm;
  final last = endsOn != null && endsOn.isBefore(day) ? endsOn : day;
  final due = scheduleIndexOn(anchor: startsOn, unit: unit, every: every, from: DateTime(last.year, last.month, last.day + 1));
  return repeatCount != null && repeatCount < due ? repeatCount : due;
}

/// The [k]-th due date of [rhythm].
DateTime _dueOf(ScheduleRhythm rhythm, int k) =>
    scheduleDueOn(anchor: rhythm.startsOn, unit: rhythm.unit, every: rhythm.every, k: k);

/// [due] moved by [months], its day kept or brought back to the last day of a shorter month (Postgres's
/// `date + interval 'n month'`).
DateTime _plusMonths(DateTime due, int months) {
  final firstOfMonth = DateTime(due.year, due.month + months);
  final daysInMonth = DateTime(firstOfMonth.year, firstOfMonth.month + 1, 0).day;
  return DateTime(firstOfMonth.year, firstOfMonth.month, due.day > daysInMonth ? daysInMonth : due.day);
}
