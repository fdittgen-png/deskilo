// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time of a rental is read on the business's own clock: the days on which the clocks change, a midnight end, a day
// before today, and the hour the form opens with.
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/money/domain/price_units.dart';
import 'package:deskilo/features/reservations/domain/rent_out_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final berlin = workspaceLocationOf('Europe/Berlin');
  const rules = PriceUnitRules();

  /// From [from] until [until], both in hours, on [day].
  RentOutTime at(DateTime day, int from, int until) => RentOutTime(day: day, startMinute: from * 60, endMinute: until * 60);

  test('a day has its own length when the clocks change', () {
    final spring = at(DateTime(2026, 3, 29), 1, 9);
    expect(spring.end(berlin, rules)!.difference(spring.start(berlin)!), const Duration(hours: 7));
    final autumn = at(DateTime(2026, 10, 25), 1, 9);
    expect(autumn.end(berlin, rules)!.difference(autumn.start(berlin)!), const Duration(hours: 9));
  });

  test('a time the clocks skip is read an hour on; one that happens twice is its second occurrence', () {
    expect(at(DateTime(2026, 3, 29), 2, 9).start(berlin), DateTime.utc(2026, 3, 29, 1));
    expect(at(DateTime(2026, 10, 25), 2, 9).start(berlin), DateTime.utc(2026, 10, 25, 1));
  });

  test('a day chosen as a length keeps its hour across the change', () {
    final time = at(DateTime(2026, 3, 28), 9, 10)..unit = PriceUnit.day;
    expect(time.start(berlin), DateTime.utc(2026, 3, 28, 8));
    expect(time.end(berlin, rules)!.isAfter(time.start(berlin)!), isTrue);
    time.units = null;
    expect(time.problem(berlin, rules, today: null), RentOutTimeProblem.length);
  });

  test('midnight as an end is the end of the day', () {
    final time = at(DateTime(2026, 5, 20), 18, 0);
    expect(time.end(berlin, rules), DateTime.utc(2026, 5, 20, 22));
    expect(time.problem(berlin, rules, today: DateTime(2026, 5, 20)), isNull);
  });

  test('no day, a day before the business\'s today, and an end that is not after the start are problems', () {
    final time = at(DateTime(2026, 5, 20), 9, 9);
    expect(time.problem(berlin, rules, today: DateTime(2026, 5, 20)), RentOutTimeProblem.endNotAfterStart);
    expect(time.problem(berlin, rules, today: DateTime(2026, 5, 21)), RentOutTimeProblem.pastDay);
    time.day = null;
    expect(time.problem(berlin, rules, today: null), RentOutTimeProblem.noDay);
  });

  test('the form opens with the next full hour of the business\'s clock, also over midnight', () {
    final morning = RentOutTime.nextHour(DateTime.utc(2026, 5, 13, 8, 20), berlin);
    expect((morning.day, morning.startMinute, morning.endMinute), (DateTime(2026, 5, 13), 11 * 60, 12 * 60));
    final late = RentOutTime.nextHour(DateTime.utc(2026, 5, 13, 20, 20), berlin);
    expect((late.day, late.startMinute, late.endMinute), (DateTime(2026, 5, 13), 23 * 60, 0));
    final night = RentOutTime.nextHour(DateTime.utc(2026, 5, 13, 21, 20), berlin);
    expect((night.day, night.startMinute, night.endMinute), (DateTime(2026, 5, 14), 0, 60));
  });
}
