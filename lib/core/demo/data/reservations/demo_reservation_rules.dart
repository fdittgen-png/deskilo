// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo's booking rules as pure functions: what the server's enforce_booking_rules, canonical_walkup_start,
// the exclusion constraint, enforce_one_place, sweep_day_end and complete_check_out decide, from the values they read.
// No state here: the book (demo_reservation_book.dart) holds it and asks these.
import '../../../codes/dk_code.dart';
import '../../../time/work_hours.dart';
import '../../../time/workspace_time.dart';
import '../demo_booking_refusal.dart';
import 'demo_reservations_domain.dart';

/// What a booking asks for: the port's create, as one value.
typedef DemoBookingAsk = ({
  String workspaceId,
  String? seatId,
  String? deskId,
  String? officeId,
  String? levelId,
  DateTime startsAt,
  DateTime endsAt,
  bool checkIn,
  String? requestId,
});

/// A booking's end is exclusive: its last instant is one second before it.
const Duration _lastInstant = Duration(seconds: 1);

/// A booking checked out the moment it began still lasted a minute.
const Duration _shortestStay = Duration(minutes: 1);

/// #634: the window LEAVES the working day at either edge -- the enforcement predicate of enforce_booking_rules
/// (migration 0120), which strictly contains "entirely outside". Hours from [WorkHours.current] (defaults
/// 8:00-17:00) on the booking's workspace-local day.
bool _touchesOutside(DateTime startsAt, DateTime endsAt) {
  final hours = WorkHours.current;
  final day = WorkspaceTime.dateOf(startsAt);
  return startsAt.isBefore(_atMinutes(day, hours.startMinutes)) ||
      endsAt.isAfter(_atMinutes(day, hours.endMinutes));
}

DateTime _atMinutes(DateTime day, int minutes) =>
    WorkspaceTime.at(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

/// THE booking contract -- the mirror of `enforce_booking_rules` v9 (migration 0122, #637). One rule set, asked by
/// every creation path the fake models: create and kioskAct. Before #637 the past-day and walk-up-today guards lived
/// in the create path alone, exactly as they lived in `create_reservation` alone server-side -- which is why the
/// wall device accepted what the plan refused.
void demoEnforceBookingRules(
  DateTime startsAt,
  DateTime endsAt, {
  required bool walkUp,
  required DateTime now,
  required bool allowPast,
  required OutsideHoursMode mode,
}) {
  final today = WorkspaceTime.dateOf(now);
  // #600: past means the booking's workspace-local DAY already ended, not its instant -- a window earlier the same
  // day stays legal.
  if (WorkspaceTime.dateOf(endsAt.subtract(_lastInstant)).isBefore(today) &&
      !allowPast) {
    // #4842: coded like the server (DKK11), so the refusal says the period is over -- never "taken".
    throw demoBookingRefusal(
      message: 'the booking lies entirely in the past',
      code: DkCode.dkk11,
    );
  }
  // #600: a walk-up check-in means "I am here NOW".
  if (walkUp && WorkspaceTime.dateOf(startsAt) != today) {
    throw demoBookingRefusal(
      message: 'a walk-up check-in must start today',
      code: DkCode.dkk12,
    );
  }
  // #634: THE outside-hours gate -- 'off' refuses any window leaving the working day, walk-up or not; 'walkup_only'
  // refuses the same unless it IS a walk-up (#637: spontaneity, not the evening -- a 06:00 walk-in passes too).
  // Pinned substrings like the server.
  if (!_touchesOutside(startsAt, endsAt)) return;
  if (mode == OutsideHoursMode.off) {
    throw demoBookingRefusal(
      message: 'bookings outside the opening hours are not allowed',
      code: DkCode.dkk16,
    );
  }
  if (mode == OutsideHoursMode.walkupOnly && !walkUp) {
    throw demoBookingRefusal(
      code: DkCode.dkk15,
      message: 'only spontaneous check-ins are possible outside the opening hours — booking ahead is not',
    );
  }
}

/// canonical_walkup_start (0113): the slot start pairing with the chosen end, or null for overtime/odd windows.
DateTime? demoCanonicalWalkupStart(
  BookingGranularity granularity,
  DateTime startsAt,
  DateTime endsAt,
) {
  final day = WorkspaceTime.dateOf(startsAt);
  final morning = HalfDayWindows.morning(day);
  final afternoon = HalfDayWindows.afternoon(day);
  final full = HalfDayWindows.fullDay(day);
  if (granularity == BookingGranularity.halfDay) {
    if (endsAt == morning.end) return morning.start;
    if (endsAt == full.end) {
      return startsAt.isBefore(afternoon.start) ? full.start : afternoon.start;
    }
    return null;
  }
  return endsAt == full.end ? full.start : null;
}

/// #1855 -- the payload a request id claims: the same id under another digest is another booking.
String demoBookingDigest(DemoBookingAsk a) =>
    '${a.seatId}|${a.deskId}|${a.officeId}|${a.levelId}|'
    '${a.startsAt.toUtc()}|${a.endsAt.toUtc()}|${a.checkIn}';

/// A booking names exactly one target.
void demoOneTarget(DemoBookingAsk a) {
  if ([a.seatId, a.deskId, a.officeId, a.levelId].whereType<String>().length !=
      1) {
    throw StateError('exactly one of seat, desk, office or level required');
  }
}

/// The exclusion constraint: an ACTIVE reservation other than [ignoreId] holds [seatId] or [officeId] in the window.
bool demoOverlapsActive(
  Iterable<Reservation> all, {
  String? seatId,
  String? officeId,
  required DateTime start,
  required DateTime end,
  String? ignoreId,
}) => all.any(
  (r) =>
      r.id != ignoreId &&
      r.isActive &&
      ((seatId != null && r.seatId == seatId) ||
          (officeId != null && r.officeId == officeId)) &&
      r.startsAt.isBefore(end) &&
      start.isBefore(r.endsAt),
);

/// enforce_one_place (#412): how many of [memberId]'s ACTIVE reservations overlap the window, not counting those on
/// [resources] (#2631: rooms and parking are no places).
int demoMemberBusy(
  Iterable<Reservation> all,
  String memberId,
  DateTime start,
  DateTime end, {
  Set<String> resources = const {},
}) => all
    .where(
      (r) =>
          !resources.contains(r.seatId) &&
          !r.rented && // a place rented is no place taken by the member, as on the server
          r.memberId == memberId &&
          r.isActive &&
          start.isBefore(r.endsAt) &&
          r.startsAt.isBefore(end),
    )
    .length;

/// #622 -- the exclusion constraint for a kiosk walk-up: an ACTIVE reservation by ANOTHER member than [memberId] on
/// the target (the badge member's own booking is the check-in path, not a conflict).
bool demoKioskBlocked(
  Iterable<Reservation> all,
  String memberId, {
  String? seatId,
  String? levelId,
  required DateTime start,
  required DateTime end,
}) => all.any(
  (r) =>
      r.isActive &&
      r.memberId != memberId &&
      ((seatId != null && r.seatId == seatId) ||
          (levelId != null && r.levelId == levelId)) &&
      r.startsAt.isBefore(end) &&
      start.isBefore(r.endsAt),
);

/// sweep_day_end (0075): a past reservation nobody checked in or out, completed at its own times; null when it stays.
Reservation? demoSweptAtDayEnd(Reservation r, DateTime now) {
  if (!r.endsAt.isBefore(now)) return null;
  return switch (r.status) {
    ReservationStatus.reserved => r.copyWith(
      status: ReservationStatus.completed,
      checkedInAt: r.startsAt,
      checkedOutAt: r.endsAt,
    ),
    ReservationStatus.checkedIn => r.copyWith(
      status: ReservationStatus.completed,
      checkedOutAt: r.endsAt,
    ),
    _ => null,
  };
}

/// The presence rule (#408 -> #573, migration 0113): a 15-minute leeway (one grid step for minute grids), OR the
/// reservation's own workspace day under day-based/hours granularity -- being early on your own slot's day is
/// presence. Pinned substrings.
void demoCheckInWindow(
  Reservation r,
  DateTime at,
  BookingGranularity granularity,
) {
  var leeway = Reservation.checkInLeeway;
  final step = granularity.stepMinutes;
  if (step != null && step > leeway.inMinutes) {
    leeway = Duration(minutes: step);
  }
  final sameDay =
      granularity.offersDayWindows &&
      at.year == r.startsAt.year &&
      at.month == r.startsAt.month &&
      at.day == r.startsAt.day;
  if (at.isBefore(r.startsAt.subtract(leeway)) && !sameDay) {
    throw demoBookingRefusal(
      message: 'check-in window not open yet',
      code: DkCode.dkk17,
    );
  }
  if (!at.isBefore(r.endsAt)) {
    throw demoBookingRefusal(
      message: 'check-in window closed',
      code: DkCode.dkk18,
    );
  }
}

/// #600 complete_check_out: the completed row records the REAL presence -- an early same-day check-in (0113) can sit
/// before its start, so the window becomes [checkedInAt, at), floored at one minute, never end <= start.
({DateTime start, DateTime end}) demoCheckedOutWindow(
  Reservation r,
  DateTime at,
) {
  var start = r.startsAt;
  final checkedIn = r.checkedInAt;
  if (checkedIn != null && checkedIn.isBefore(start)) start = checkedIn;
  var end = at.isBefore(r.endsAt) ? at : r.endsAt;
  if (!end.isAfter(start)) end = start.add(_shortestStay);
  return (start: start, end: end);
}

/// [first] the given number of [days] later, at the same time of day on the clock of the business.
DateTime _sameTimeLater(DateTime first, int days) {
  final wall = WorkspaceTime.wall(first);
  // what the clock does not show, the seconds, goes along
  final rest = first.difference(WorkspaceTime.at(wall.year, wall.month, wall.day, wall.hour, wall.minute));
  return WorkspaceTime.at(wall.year, wall.month, wall.day + days, wall.hour, wall.minute).add(rest);
}

/// The windows a series steps through up to [until]: by calendar days, a week at a time for a weekly one, and only
/// Monday to Friday for a weekdays one. The days are those of the business: on a device in another zone every date
/// keeps its hour.
Iterable<({DateTime start, DateTime end})> demoSeriesWindows(
  DateTime firstStart,
  DateTime firstEnd,
  SeriesPattern pattern,
  DateTime until,
) sync* {
  final step = pattern == SeriesPattern.weekly ? DateTime.daysPerWeek : 1;
  var start = firstStart;
  for (var days = step; !start.isAfter(until); days += step) {
    if (pattern != SeriesPattern.weekdays || WorkspaceTime.wall(start).weekday <= DateTime.friday) {
      yield (start: start, end: _sameTimeLater(firstEnd, days - step));
    }
    start = _sameTimeLater(firstStart, days);
  }
}
