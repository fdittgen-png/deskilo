// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a booking uses before it is made: half-days of the plan, extra half-days that were granted, half-days of a carnet,
// or a charge for each half-day beyond. The rules are the server's (member_month_units, assert_member_quota and
// rebalance_member_credits); no figure is invented here, only counted from what the statement and the carnets answer.
import 'dart:math' as math;

import '../../../core/time/work_hours.dart';
import '../../../core/time/workspace_time.dart';
import '../../money/domain/statement.dart';
import '../../workspace/domain/booking_granularity.dart';
import '../../workspace/domain/booking_policies.dart';
import '../../workspace/domain/overage_policy.dart';

/// A booking as the half-days are counted: its times, and whether its place uses half-days at all (a room does not).
typedef CountedBooking = ({DateTime start, DateTime end, bool usesHalfDays});

/// How a business counts half-days.
class HalfDayCount {
  const HalfDayCount({required this.granularity, required this.hours, required this.outside});

  final BookingGranularity granularity;
  final WorkHours hours;

  /// What a booking wholly outside the working hours counts.
  final OutsideHoursMode outside;

  /// The half-days [booking] adds to its day, beside the [others] the same person holds: a second booking of a morning
  /// adds none, and by the hour a day never counts more than two.
  int added(CountedBooking booking, Iterable<CountedBooking> others) =>
      math.max(0, _unitsOf([...others, booking], booking) - _unitsOf([...others], booking));

  /// The half-days of the day [of] starts on.
  int _unitsOf(List<CountedBooking> held, CountedBooking of) {
    final day = WorkspaceTime.dateOf(of.start);
    final counted = [
      for (final b in held)
        if (b.usesHalfDays && WorkspaceTime.dateOf(b.start) == day && _counts(b, held)) b,
    ];
    if (counted.isEmpty) return 0;
    if (granularity != BookingGranularity.hours) {
      return {for (final b in counted) WorkspaceTime.minutesOfDay(b.start) < hours.halfBoundaryMinutes}.length;
    }
    final minutes = counted.fold(0, (sum, b) => sum + b.end.difference(b.start).inMinutes);
    return (minutes / (hours.halfDayHours * 60)).ceil().clamp(1, 2);
  }

  /// Whether [b] counts: always when it touches the working hours; outside them never where such bookings are free, and
  /// otherwise only when the person has no other booking in the hours of that day.
  bool _counts(CountedBooking b, List<CountedBooking> held) {
    final last = WorkspaceTime.dateOf(b.end.subtract(const Duration(seconds: 1)));
    for (var day = WorkspaceTime.dateOf(b.start); !day.isAfter(last); day = DateTime(day.year, day.month, day.day + 1)) {
      if (_touchesHours(b, day)) return true;
    }
    if (outside == OutsideHoursMode.free) return false;
    final day = WorkspaceTime.dateOf(b.start);
    return !held.any((other) => _touchesHours(other, day));
  }

  /// Whether [b] overlaps the working hours of [day].
  bool _touchesHours(CountedBooking b, DateTime day) {
    DateTime at(int minutes) => WorkspaceTime.at(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
    return b.start.isBefore(at(hours.endMinutes)) && b.end.isAfter(at(hours.startMinutes));
  }
}

/// What the bookings of one month ([period], yyyy-MM) use, part by part.
class BookingUse {
  const BookingUse({
    required this.period,
    this.withinPlan,
    this.granted,
    this.carnet,
    this.chargedCents,
    this.uncovered = 0,
    this.refused = false,
  });

  /// Counts [added] half-days on top of [month]. [carnetLeft] is what the person's carnets still hold; null when that
  /// could not be read, and then nothing is said about a carnet or a refusal.
  factory BookingUse.of(Statement month, {required int added, required int? carnetLeft}) {
    final before = month.usedHalfDays;
    final after = before + added;
    final included = month.includedHalfDays;
    final cap = month.capHalfDays;
    int part(int from, int to) => math.max(0, math.min(after, to) - math.max(before, from));
    final inPlan = part(0, included);
    final inGranted = part(included, cap);
    final payg = month.overagePolicy == OveragePolicy.payg;
    // Pay-as-you-go never draws on a carnet: each half-day beyond is charged. For everybody else the carnets must hold
    // what the month is short of, less what they already gave to it.
    final given = math.max(0, before - included) - month.extraHalfDays;
    final int short = payg ? 0 : math.max<int>(0, after - cap - math.max<int>(0, given));
    final int fromCarnet = math.min<int>(short, carnetLeft ?? 0);
    return BookingUse(
      period: month.period,
      withinPlan: inPlan > 0 ? (used: math.min(after, included), included: included) : null,
      granted: inGranted > 0 ? (count: inGranted, left: cap - math.max(before, included)) : null,
      carnet: fromCarnet > 0 ? (count: fromCarnet, left: carnetLeft!) : null,
      chargedCents: payg && after > cap ? (after - math.max<int>(before, cap)) * month.overageRateCents : null,
      uncovered: short - fromCarnet,
      refused: carnetLeft != null && short > carnetLeft,
    );
  }

  final String period;

  /// The plan's half-days used with this booking, of those the plan has; null when it takes none of them.
  final ({int used, int included})? withinPlan;

  /// Half-days taken of the extra ones granted for the month, of those left.
  final ({int count, int left})? granted;

  /// Half-days taken of the carnets, of those left.
  final ({int count, int left})? carnet;

  /// What the half-days beyond the plan cost; null when none is charged.
  final int? chargedCents;

  /// Half-days nothing covers: the server refuses them, unless a carnet that could not be read holds them.
  final int uncovered;

  /// Whether the plan refuses the booking.
  final bool refused;

  /// Whether the parts say all there is to say about what the booking costs. A granted half-day is allowed here, while
  /// the statement counts it as an extra one: then nothing is said to be free.
  bool get isWholeAnswer => granted == null && (uncovered == 0 || refused);
}
