// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Days, periods, opening hours and the minutes an item takes on a day are right at the end of a month and a year, at
// midnight and over a change of the clock.
import 'package:schedule_board_core/schedule_board_core.dart';
import 'package:test/test.dart';

import 'paris.dart';

void main() {
  const paris = Paris();

  group('Day', () {
    test('knows its date, its weekday and its text', () {
      final day = Day.of(2026, 2, 3);
      expect((day.year, day.month, day.dayOfMonth, day.weekday, day.iso), (2026, 2, 3, DateTime.tuesday, '2026-02-03'));
      expect(Day.of(1969, 12, 31).number, -1);
      expect(Day.of(1969, 12, 31).weekday, DateTime.wednesday);
    });

    test('is read from its own text, and from nothing else', () {
      expect(Day.tryParse('2026-02-03'), Day.of(2026, 2, 3));
      for (final no in [null, '', '2026-2-3', '2026-02-30', '2026-13-01', '2026-02-03T10:00', 'tomorrow']) {
        expect(Day.tryParse(no), isNull, reason: '$no');
      }
    });

    test('adds days over the end of a year and a leap day', () {
      expect((Day.of(2027, 12, 31) + 1).iso, '2028-01-01');
      expect((Day.of(2028, 2, 28) + 1).iso, '2028-02-29');
      expect(Day.of(2028, 3, 1).since(Day.of(2028, 2, 1)), 29);
    });

    test('a week starts on the day the reader starts it', () {
      final wednesday = Day.of(2026, 2, 4);
      expect(wednesday.startOfWeek(DateTime.monday).iso, '2026-02-02');
      expect(wednesday.startOfWeek(DateTime.sunday).iso, '2026-02-01');
      expect(wednesday.startOfWeek(DateTime.saturday).iso, '2026-01-31');
      expect(Day.of(2026, 2, 2).startOfWeek(DateTime.monday).iso, '2026-02-02');
    });

    test('a month later is the last day when the month is too short', () {
      expect(Day.of(2026, 1, 31).addMonths(1).iso, '2026-02-28');
      expect(Day.of(2026, 1, 15).addMonths(1).iso, '2026-02-15');
      expect(Day.of(2026, 1, 15).addMonths(-1).iso, '2025-12-15');
      expect(Day.of(2026, 3, 31).addMonths(-1).iso, '2026-02-28');
    });
  });

  group('minutesOn', () {
    MinuteSpan? on(Day day, DateTime start, DateTime end) => minutesOn(day, start, end, paris);

    test('cuts an item at midnight and leaves out the day that begins there', () {
      final start = paris.instantOf(Day.of(2026, 2, 3), 22 * 60);
      final end = paris.instantOf(Day.of(2026, 2, 4), 60);
      expect(on(Day.of(2026, 2, 3), start, end), (from: 1320, to: 1440));
      expect(on(Day.of(2026, 2, 4), start, end), (from: 0, to: 60));
      expect(on(Day.of(2026, 2, 5), start, end), isNull);
      expect(on(Day.of(2026, 2, 4), start, paris.instantOf(Day.of(2026, 2, 3), minutesPerDay)), isNull);
    });

    test('keeps nine o\'clock at nine o\'clock on both sides of a clock change', () {
      for (final day in [Day.of(2026, 3, 28), Day.of(2026, 3, 29), Day.of(2026, 10, 25), Day.of(2026, 10, 26)]) {
        expect(paris.wallOf(paris.instantOf(day, 540)), (day: day, minute: 540), reason: day.iso);
      }
    });

    test('an item over the hour that comes twice keeps its real length', () {
      // 02:45 summer time to 02:15 winter time: half an hour.
      final start = DateTime.utc(2026, 10, 25, 0, 45), end = DateTime.utc(2026, 10, 25, 1, 15);
      expect(on(Day.of(2026, 10, 25), start, end), (from: 165, to: 195));
    });

    test('daysOf names each day touched, midnight excluded', () {
      final start = paris.instantOf(Day.of(2026, 2, 3), 0);
      expect(daysOf(start, paris.instantOf(Day.of(2026, 2, 5), 0), paris).toString(), '2026-02-03..2026-02-04');
      expect(daysOf(start, start, paris).length, 1);
    });
  });

  group('periods', () {
    test('a period names its days and steps by itself', () {
      final day = Day.of(2026, 2, 4);
      expect(BoardPeriod.day.rangeOf(day).toString(), '2026-02-04..2026-02-04');
      expect(BoardPeriod.threeDays.rangeOf(day).toString(), '2026-02-04..2026-02-06');
      expect(BoardPeriod.week.rangeOf(day).toString(), '2026-02-02..2026-02-08');
      expect(BoardPeriod.month.rangeOf(day).toString(), '2026-02-01..2026-02-28');
      expect(BoardPeriod.week.step(day, -1).iso, '2026-01-28');
      expect(BoardPeriod.month.step(Day.of(2026, 1, 31), 1).iso, '2026-02-28');
    });

    test('a month is drawn in whole weeks, four to six of them', () {
      expect(monthWeeks(Day.of(2027, 2, 10)).length, 4);
      expect(monthWeeks(Day.of(2026, 2, 10)).length, 5);
      expect(monthWeeks(Day.of(2026, 8, 10)).length, 6);
      expect(monthWeeks(Day.of(2026, 2, 10), firstWeekday: DateTime.sunday).first.first.iso, '2026-02-01');
    });

    test('an item outside the hours widens the day to whole hours', () {
      const options = BoardOptions(shown: (from: 480, to: 1080));
      final day = Day.of(2026, 2, 3);
      Placement at(int from, int to, {bool allDay = false}) =>
          Placement(start: paris.instantOf(day, from), end: paris.instantOf(day, to), allDay: allDay);
      expect(hoursFor([day], [at(540, 600)], options, paris), (from: 480, to: 1080));
      expect(hoursFor([day], [at(390, 450), at(1110, 1130)], options, paris), (from: 360, to: 1140));
      expect(hoursFor([day], [at(0, 1440, allDay: true)], options, paris), (from: 480, to: 1080));
      expect(hoursFor([day + 1], [at(390, 450)], options, paris), (from: 480, to: 1080));
    });

    test('a weekday that is left out comes back for what would be seen nowhere else', () {
      const options = BoardOptions(weekdays: {1, 2, 3, 4, 5});
      final monday = Day.of(2026, 2, 2), week = DayRange(monday, monday + 6);
      Placement on(int first, int last) =>
          Placement(start: paris.instantOf(monday + first, 600), end: paris.instantOf(monday + last, 660));
      expect(weekdaysFor(week, [on(1, 1)], options, paris), {1, 2, 3, 4, 5});
      expect(weekdaysFor(week, [on(6, 6)], options, paris), {1, 2, 3, 4, 5, 7});
      expect(weekdaysFor(week, [on(4, 7)], options, paris), {1, 2, 3, 4, 5}, reason: 'it is seen on Friday');
      expect(weekdaysFor(week, [on(13, 13)], options, paris), {1, 2, 3, 4, 5}, reason: 'it stands in another week');
    });

    test('snaps to the step', () {
      const options = BoardOptions(step: 15);
      expect([options.snap(67), options.snap(68), options.snapDown(74)], [60, 75, 60]);
    });
  });

  group('opening hours', () {
    final hours = OpenHours.same(
      const [1, 2, 3, 4, 5],
      from: 480,
      to: 1080,
      closures: {Day.of(2026, 5, 1): 'Labour Day'},
    );

    test('a closure closes a weekday that is open', () {
      expect(hours.isOpenOn(Day.of(2026, 4, 30)), isTrue);
      expect(hours.isOpenOn(Day.of(2026, 5, 1)), isFalse);
      expect(hours.isOpenOn(Day.of(2026, 5, 2)), isFalse);
      expect(hours.closedWithin(Day.of(2026, 4, 30), (from: 420, to: 1140)), [
        (from: 420, to: 480),
        (from: 1080, to: 1140),
      ]);
      expect(hours.closedWithin(Day.of(2026, 5, 1), (from: 420, to: 1140)), [(from: 420, to: 1140)]);
    });

    test('what is free is what is open and not taken, long enough to use', () {
      final open = [(from: 480, to: 720), (from: 780, to: 1080)];
      final busy = [(from: 900, to: 960), (from: 540, to: 600), (from: 590, to: 610)];
      expect(freeSpans(open, busy), [
        (from: 480, to: 540),
        (from: 610, to: 720),
        (from: 780, to: 900),
        (from: 960, to: 1080),
      ]);
      expect(freeSpans(open, busy, atLeast: 115), [(from: 780, to: 900), (from: 960, to: 1080)]);
      expect(freeSpans(open, [(from: 0, to: 1440)]), isEmpty);
    });
  });
}
