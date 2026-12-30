// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a booking uses before it is made, against the rules the server counts and charges by.
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/reservations/domain/booking_use.dart';
import 'package:deskilo/features/workspace/domain/overage_policy.dart';
import 'package:flutter_test/flutter_test.dart';

/// A month with [included] half-days and [granted] extra ones, of which [used] are used and [extra] charged as beyond.
Statement _month({
  int included = 46,
  int used = 12,
  int granted = 0,
  int extra = 0,
  OveragePolicy policy = OveragePolicy.blocked,
}) => Statement(
  period: '2026-05',
  subscriptionPct: 100,
  feeCents: 0,
  includedHalfDays: included,
  openDays: 23,
  usedHalfDays: used,
  extraHalfDays: extra,
  overageCents: 0,
  creditsCents: 0,
  balanceCents: 0,
  overagePolicy: policy,
  overageRateCents: 1500,
  grantedHalfDays: granted,
);

/// A business in Paris that opens from 8 to 18.
final _calendar = WorkspaceCalendar(
  timezone: 'Europe/Paris',
  openWeekdays: const [1, 2, 3, 4, 5],
  workHours: const WorkHours(
    startMinutes: 480,
    halfBoundaryMinutes: 720,
    endMinutes: 1080,
    halfDayHours: 4,
    fullDayHours: 8,
  ),
  closures: const [],
);

/// A booking on 14 May 2026, on the clock of the business, of a place that uses half-days.
CountedBooking _at(int from, int to, {bool usesHalfDays = true}) =>
    (start: _calendar.at(2026, 5, 14, from), end: _calendar.at(2026, 5, 14, to), usesHalfDays: usesHalfDays);

void main() {
  HalfDayCount count({required bool byTheHour, bool outsideIsFree = false}) =>
      HalfDayCount(calendar: _calendar, byTheHour: byTheHour, outsideIsFree: outsideIsFree);

  test('a second booking of the same morning uses no further half-day', () {
    final byHalf = count(byTheHour: false);
    expect(byHalf.added(_at(8, 12), const []), 1);
    expect(byHalf.added(_at(10, 11), [_at(8, 9)]), 0);
    expect(byHalf.added(_at(13, 17), [_at(8, 12)]), 1);
    expect(byHalf.added(_at(10, 11), [_at(8, 9, usesHalfDays: false)]), 1, reason: 'a room uses no half-day');
  });

  test('a day is counted by the time booked on it, in one piece or in two', () {
    final rule = WorkspaceCalendar(
      timezone: _calendar.timezone,
      openWeekdays: _calendar.openWeekdays,
      workHours: _calendar.workHours,
      closures: const [],
      wholeDayCountsTwoFrom: DateTime(2026, 5),
    );
    final byHalf = HalfDayCount(calendar: rule, byTheHour: false, outsideIsFree: false);
    expect(byHalf.added(_at(8, 17), const []), 2);
    expect(byHalf.added(_at(8, 17), [_at(9, 10)]), 1, reason: 'the morning is used already');
    expect(byHalf.added(_at(11, 17), [_at(8, 11)]), 1, reason: 'the rest of the day adds the other half');
    expect(byHalf.added(_at(11, 13), [_at(8, 9)]), 0, reason: 'three hours are no day, however far apart');
    expect(HalfDayCount(calendar: rule, byTheHour: true, outsideIsFree: false).added(_at(8, 12), const []), 1);
  });

  test('where the server names no first day of the rule, a day counts the halves its bookings begin in', () {
    expect(count(byTheHour: false).added(_at(8, 17), const []), 1);
  });

  test('by the hour a day counts its hours, two half-days at most', () {
    final byHour = count(byTheHour: true);
    expect(byHour.added(_at(8, 11), const []), 1);
    expect(byHour.added(_at(12, 13), [_at(8, 11)]), 0);
    expect(byHour.added(_at(8, 13), const []), 2);
    expect(byHour.added(_at(14, 18), [_at(8, 13)]), 0);
  });

  test('outside the working hours a booking counts by the rule of the business', () {
    expect(count(byTheHour: false, outsideIsFree: true).added(_at(19, 20), const []), 0);
    expect(count(byTheHour: false).added(_at(19, 20), const []), 1);
    expect(count(byTheHour: false).added(_at(19, 20), [_at(8, 9)]), 0, reason: 'the day is used already');
  });

  test('the plan first, with this booking counted in', () {
    final use = BookingUse.of(_month(), added: 1, carnetLeft: 10);
    expect(use.withinPlan, (used: 13, included: 46));
    expect((use.carnet, use.chargedCents, use.refused, use.isWholeAnswer), (null, null, false, true));
  });

  test('then the carnet, and a refusal when it does not hold enough', () {
    final both = BookingUse.of(_month(used: 45), added: 2, carnetLeft: 10);
    expect(both.withinPlan, (used: 46, included: 46));
    expect(both.carnet, (count: 1, left: 10));
    final refused = BookingUse.of(_month(used: 46), added: 2, carnetLeft: 1);
    expect((refused.refused, refused.isWholeAnswer), (true, true));
    final spent = BookingUse.of(_month(used: 49), added: 1, carnetLeft: 7);
    expect(spent.carnet, (count: 1, left: 7), reason: 'what the carnet already gave is not asked of it again');
  });

  test('pay-as-you-go charges each half-day beyond and leaves the carnet alone', () {
    final use = BookingUse.of(_month(used: 45, policy: OveragePolicy.payg), added: 3, carnetLeft: 10);
    expect(use.withinPlan, (used: 46, included: 46));
    expect((use.chargedCents, use.carnet, use.refused), (3000, null, false));
  });

  test('a carnet that may not be read claims nothing', () {
    final use = BookingUse.of(_month(used: 46), added: 1, carnetLeft: null);
    expect((use.uncovered, use.refused, use.carnet, use.isWholeAnswer), (1, false, null, false));
  });

  test('a granted half-day is said, and that the statement settles it', () {
    final use = BookingUse.of(_month(used: 46, granted: 4), added: 1, carnetLeft: 0);
    expect((use.granted, use.refused, use.isWholeAnswer), ((count: 1, left: 4), false, false));
  });
}
