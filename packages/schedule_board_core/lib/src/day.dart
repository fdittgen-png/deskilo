// SPDX-License-Identifier: AGPL-3.0-or-later

const _millisecondsPerDay = 86400000;

/// A calendar day without a time and without a zone, counted from 1 January 1970.
///
/// Days are whole numbers, so adding one never lands an hour off on the days a clock changes.
extension type const Day(int number) implements Object {
  /// [day] of [month] in [year]; a value out of range rolls over, as in [DateTime.utc].
  Day.of(int year, int month, int day)
    : number = DateTime.utc(year, month, day).millisecondsSinceEpoch ~/ _millisecondsPerDay;

  /// The day [date] names; its time and its zone are ignored.
  Day.fromDate(DateTime date) : this.of(date.year, date.month, date.day);

  /// The day [text] writes as `2026-02-03`; null for anything else, also for a day no month has.
  static Day? tryParse(String? text) {
    final parts = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text ?? '');
    if (parts == null) return null;
    final day = Day.of(int.parse(parts[1]!), int.parse(parts[2]!), int.parse(parts[3]!));
    return day.iso == text ? day : null;
  }

  /// This day at midnight UTC.
  DateTime get utcMidnight => DateTime.fromMillisecondsSinceEpoch(number * _millisecondsPerDay, isUtc: true);

  int get year => utcMidnight.year;
  int get month => utcMidnight.month;
  int get dayOfMonth => utcMidnight.day;

  /// Monday 1 to Sunday 7, as [DateTime.weekday].
  int get weekday => (number + 3) % 7 + 1;

  Day operator +(int days) => Day(number + days);
  Day operator -(int days) => Day(number - days);
  bool operator <(Day other) => number < other.number;
  bool operator <=(Day other) => number <= other.number;
  bool operator >(Day other) => number > other.number;
  bool operator >=(Day other) => number >= other.number;

  /// The days from [other] to this one; negative when this one is earlier.
  int since(Day other) => number - other.number;

  /// The first day of this day's week, when weeks start on [firstWeekday].
  Day startOfWeek(int firstWeekday) => this - (weekday - firstWeekday) % 7;

  Day get firstOfMonth => Day.of(year, month, 1);
  Day get lastOfMonth => Day.of(year, month + 1, 0);

  /// The same day [months] later, or the month's last day when it has no such day.
  Day addMonths(int months) {
    final last = Day.of(year, month + months + 1, 0);
    return last - (last.dayOfMonth - dayOfMonth).clamp(0, 31);
  }

  /// `2026-02-03`.
  String get iso => utcMidnight.toIso8601String().substring(0, 10);
}

/// The days from [first] to [last], both included.
final class DayRange {
  const DayRange(this.first, this.last);

  const DayRange.single(Day day) : this(day, day);

  final Day first;
  final Day last;

  int get length => last.since(first) + 1;

  List<Day> get days => [for (var i = 0; i < length; i++) first + i];

  bool contains(Day day) => first <= day && day <= last;

  @override
  bool operator ==(Object other) => other is DayRange && other.first == first && other.last == last;

  @override
  int get hashCode => Object.hash(first, last);

  @override
  String toString() => '${first.iso}..${last.iso}';
}
