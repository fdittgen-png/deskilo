// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/plan/domain/half_day_windows.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';

import '../../codes/dk_code.dart';
import '../../time/calendar_days.dart';
import 'demo_booking_refusal.dart';
import 'fixture_clock.dart';

/// In-memory [ReservationRepository] mimicking the DB exclusion constraint
/// and the RPC state checks (fakes over mocks).
class FakeReservationRepository with ReadsLeaveNothingOut implements ReservationRepository {
  /// [_actor] — #1565: the signed-in member, READ on every call instead
  /// of captured once. Demo passes its fixture's active member, so a
  /// persona switch re-attributes the bookings that follow it; the
  /// suite's own tests keep the fixed [myMemberId].
  FakeReservationRepository({
    String myMemberId = 'member-1',
    this._actor,
  })  : _fixedMemberId = myMemberId;

  final String _fixedMemberId;
  final String Function()? _actor;

  /// Whose booking [create] stamps, and whose conflicts it checks.
  String get myMemberId => _actor?.call() ?? _fixedMemberId;

  final reservations = <Reservation>[];

  /// #1135 — how many times [create] was ENTERED, refused or not.
  ///
  /// Counting rows cannot tell "the app never asked" from "the app asked
  /// and the server said no", and that distinction is the whole point of
  /// the fix: a request that cannot succeed must not leave the device.
  int createCalls = 0;

  /// The workspace granularity the SERVER would read (#573): the fake
  /// mirrors the canonical walk-up snap-back and the same-day presence
  /// rule only when a test sets a day-based/hours granularity.
  BookingGranularity granularity = BookingGranularity.flexible;

  @override
  Future<Reservation?> fetchById(String reservationId) async =>
      reservations.where((r) => r.id == reservationId).firstOrNull;
  var _nextId = 1;
  /// Mirror of booking_rules.allow_past_bookings (#600) — OFF like the
  /// server default; tests flip it to exercise the backfill path.
  bool allowPastBookings = false;

  /// Mirror of booking_rules.outside_hours_mode (#624, four-valued
  /// since #634) — charged like the server's absent default. Only the
  /// refusing modes are mirrored here (creation-side); the free/charged
  /// counting is quota math and lives server-side.
  OutsideHoursMode outsideHoursMode = OutsideHoursMode.charged;

  /// #634: the window LEAVES the working day at either edge — the
  /// enforcement predicate of enforce_booking_rules (migration 0120),
  /// which strictly contains "entirely outside". Hours from
  /// [WorkHours.current] (defaults 8:00–17:00) on the booking's
  /// workspace-local day.
  bool _touchesOutside(DateTime startsAt, DateTime endsAt) {
    final hours = WorkHours.current;
    final day = WorkspaceTime.dateOf(startsAt);
    return startsAt.isBefore(_atMinutes(day, hours.startMinutes)) ||
        endsAt.isAfter(_atMinutes(day, hours.endMinutes));
  }

  DateTime _atMinutes(DateTime day, int minutes) => WorkspaceTime.at(
      day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

  /// THE booking contract — the mirror of `enforce_booking_rules` v9
  /// (migration 0122, #637). One rule set, asked by every creation path
  /// the fake models: [create] and [kioskAct]. Before #637 the past-day
  /// and walk-up-today guards lived in the create path alone, exactly
  /// as they lived in `create_reservation` alone server-side — which is
  /// why the wall device accepted what the plan refused.
  void _enforceBookingRules(
    DateTime startsAt,
    DateTime endsAt, {
    required bool walkUp,
  }) {
    // #600: past means the booking's workspace-local DAY already ended,
    // not its instant — a window earlier the same day stays legal.
    final lastDay =
        WorkspaceTime.dateOf(endsAt.subtract(_lastInstant));
    if (lastDay.isBefore(WorkspaceTime.dateOf(now())) && !allowPastBookings) {
      throw StateError('the booking lies entirely in the past');
    }
    // #600: a walk-up check-in means "I am here NOW".
    if (walkUp &&
        WorkspaceTime.dateOf(startsAt) != WorkspaceTime.dateOf(now())) {
      throw StateError('a walk-up check-in must start today');
    }
    // #634: THE outside-hours gate — 'off' refuses any window leaving
    // the working day, walk-up or not; 'walkup_only' refuses the same
    // unless it IS a walk-up (#637: spontaneity, not the evening — a
    // 06:00 walk-in passes too). Pinned substrings like the server.
    if (_touchesOutside(startsAt, endsAt)) {
      if (outsideHoursMode == OutsideHoursMode.off) {
        throw demoBookingRefusal(message: 'bookings outside the opening hours are not allowed', code: DkCode.dkk16);
      }
      if (outsideHoursMode == OutsideHoursMode.walkupOnly && !walkUp) {
        throw demoBookingRefusal(
            code: DkCode.dkk15, message: 'only spontaneous check-ins are possible '
                'outside the opening hours — booking ahead is not');
      }
    }
  }

  /// The fake's clock — defaults to [kTestNow], matching the
  /// FixedClock the standard overrides install (#408: the check-in
  /// window enforcement below must agree with the seeded times).
  DateTime Function() now = () => kTestNow;

  /// Mirror of `member_simultaneous_allowance` (#628, migration 0119):
  /// how many overlapping active reservations one member may hold. 1 is
  /// the server's fallback and the historical one-place-at-a-time
  /// (#412); tests raise it to exercise the configured allowance.
  int simultaneousAllowance = BookingPolicies.defaultSimultaneous;
  int allowanceFor(String memberId) => simultaneousAllowance; // #4284: a Demo space follows its own policy
  final resourceSeatIds = <String>{}; // #2631: rooms/parking are no places (seat_is_resource)

  /// One place at a time (#412, `enforce_one_place` v2): a member whose
  /// ACTIVE reservations already cover the window [simultaneousAllowance]
  /// times over cannot take another — pinned substring, like the server.
  void _assertMemberFree(String memberId, DateTime start, DateTime end, {String? seatId}) {
    if (resourceSeatIds.contains(seatId)) return;
    final busy = reservations.where((r) =>
            !resourceSeatIds.contains(r.seatId) && r.memberId == memberId &&
            r.isActive &&
            start.isBefore(r.endsAt) &&
            r.startsAt.isBefore(end)).length;
    if (busy >= allowanceFor(memberId)) {
      throw demoBookingRefusal(
          message: 'you already have a reservation in that period', code: DkCode.dkk19);
    }
  }

  bool _overlapsActive(
    String? seatId,
    String? officeId,
    DateTime start,
    DateTime end, {
    String? ignoreId,
  }) {
    return reservations.any((r) =>
        r.id != ignoreId &&
        r.isActive &&
        ((seatId != null && r.seatId == seatId) ||
            (officeId != null && r.officeId == officeId)) &&
        r.startsAt.isBefore(end) &&
        start.isBefore(r.endsAt));
  }

  /// Mirrors `sweep_day_end` (0075): with the workspace flag on, any
  /// fetch first completes past reservations nobody checked in or out.
  /// The server gates on `feature_flags.autoCheckInOut`; tests flip this
  /// bool instead.
  bool autoCheckInOut = false;

  void _sweepDayEnd(String workspaceId) {
    if (!autoCheckInOut) return;
    for (var i = 0; i < reservations.length; i++) {
      final r = reservations[i];
      if (r.workspaceId != workspaceId) continue;
      if (!r.endsAt.isBefore(kTestNow)) continue;
      if (r.status == ReservationStatus.reserved) {
        reservations[i] = r.copyWith(
          status: ReservationStatus.completed,
          checkedInAt: r.startsAt,
          checkedOutAt: r.endsAt,
        );
      } else if (r.status == ReservationStatus.checkedIn) {
        reservations[i] = r.copyWith(
          status: ReservationStatus.completed,
          checkedOutAt: r.endsAt,
        );
      }
    }
  }

  @override
  Future<List<Reservation>> fetchAllForExport(String workspaceId) async =>
      [...reservations.where((r) => r.workspaceId == workspaceId)]
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  /// #1848 — a test that proves the unavailable state: every window read
  /// fails until it is switched off.
  bool failWindowReads = false;

  @override
  Future<List<Reservation>> fetchWindow(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    if (failWindowReads) throw StateError('the window read failed');
    _sweepDayEnd(workspaceId);
    return reservations
        .where((r) =>
            r.workspaceId == workspaceId &&
            r.startsAt.isBefore(to) &&
            from.isBefore(r.endsAt))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  @override
  Future<String> create({
    required String workspaceId,
    String? seatId,
    String? deskId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
    bool checkIn = false,
    String? requestId,
  }) async {
    createCalls++;
    // #1855 — the server's claim (0214/0350) mirrored: the same request id
    // with the same payload returns the original booking; another payload
    // under the same id is refused by name. [failNextCreateTransport]
    // loses the ANSWER of a call that booked, which is the whole case.
    final digest = '$seatId|$deskId|$officeId|$levelId|'
        '${startsAt.toUtc()}|${endsAt.toUtc()}|$checkIn';
    if (requestId != null) {
      final claim = _requests[requestId];
      if (claim != null) {
        if (claim.digest != digest) {
          throw StateError('that request id was used for a different booking');
        }
        return claim.reservationId;
      }
    }
    final targets =
        [seatId, deskId, officeId, levelId].whereType<String>().length;
    if (targets != 1) {
      throw StateError('exactly one of seat, desk, office or level required');
    }
    // #637: the ONE contract, the same one kioskAct asks below.
    _enforceBookingRules(startsAt, endsAt, walkUp: checkIn);
    // #573 — a day-based walk-up check-in books the SLOT the chosen end
    // belongs to: the start snaps back; if the early slot part is taken,
    // ONE retry anchors at now() (mirroring create_reservation v9).
    var snapped = false;
    if (checkIn && granularity.isDayBased) {
      final canon = _canonicalStartFor(startsAt, endsAt);
      if (canon != null && canon.isBefore(startsAt)) {
        startsAt = canon;
        snapped = true;
      }
    }
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        _validateCreate(
          seatId: seatId,
          deskId: deskId,
          officeId: officeId,
          levelId: levelId,
          startsAt: startsAt,
          endsAt: endsAt,
        );
        break;
        // The retry below IS the handling: the first attempt snapped a
        // window the rules refuse, so it is tried again unsnapped. There
        // is no fault to report.
      } catch (e, st) {
        if (attempt == 1 &&
            snapped &&
            startsAt.isBefore(now()) &&
            now().isBefore(endsAt)) {
          startsAt = now();
        } else {
          Error.throwWithStackTrace(e, st);
        }
      }
    }
    final reservation = Reservation(
      id: 'res-${_nextId++}',
      workspaceId: workspaceId,
      seatId: seatId,
      deskId: deskId,
      officeId: officeId,
      levelId: levelId,
      memberId: myMemberId,
      startsAt: startsAt,
      endsAt: endsAt,
      status:
          checkIn ? ReservationStatus.checkedIn : ReservationStatus.reserved,
      checkedInAt: checkIn ? now() : null,
    );
    reservations.add(reservation);
    if (requestId != null) {
      _requests[requestId] = (digest: digest, reservationId: reservation.id);
      lastRequestId = requestId;
    }
    if (failNextCreateTransport) {
      // Booked — and the answer is lost on the way back. The wording is
      // what `isTransientNetworkFailure` recognises (no dart:io here: the
      // Demo backend also runs on the web).
      failNextCreateTransport = false;
      throw StateError('connection reset by peer');
    }
    return reservation.id;
  }

  /// #1855 — the claims `create` recorded, by request id.
  final _requests = <String, ({String digest, String reservationId})>{};

  /// #1855 — the request id the last claiming `create` carried.
  String? lastRequestId;

  /// #1855 — the next `create` books and then throws a transport failure,
  /// so the caller holds an intent whose outcome it does not know.
  bool failNextCreateTransport = false;

  /// #1855 — how many times the outcome of a request was asked.
  int outcomeCalls = 0;

  @override
  Future<RequestOutcome> requestOutcome(
    String workspaceId,
    String requestId,
  ) async {
    outcomeCalls++;
    final claim = _requests[requestId];
    final reservation = claim == null
        ? null
        : reservations.where((r) => r.id == claim.reservationId).firstOrNull;
    if (claim == null || reservation?.workspaceId != workspaceId) {
      return const RequestOutcome(status: RequestOutcomeStatus.absent);
    }
    return RequestOutcome(
      status: RequestOutcomeStatus.committed,
      reservationId: claim.reservationId,
      reservationStatus: reservation!.status.name,
    );
  }

  /// canonical_walkup_start (0113): the slot start pairing with the
  /// chosen end, or null for overtime/odd windows.
  DateTime? _canonicalStartFor(DateTime startsAt, DateTime endsAt) {
    final day = WorkspaceTime.dateOf(startsAt);
    final morning = HalfDayWindows.morning(day);
    final afternoon = HalfDayWindows.afternoon(day);
    final full = HalfDayWindows.fullDay(day);
    if (granularity == BookingGranularity.halfDay) {
      if (endsAt == morning.end) return morning.start;
      if (endsAt == full.end) {
        return startsAt.isBefore(afternoon.start)
            ? full.start
            : afternoon.start;
      }
      return null;
    }
    return endsAt == full.end ? full.start : null;
  }

  void _validateCreate({
    String? seatId,
    String? deskId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) {
    if (levelId != null &&
        reservations.any((r) =>
            r.levelId == levelId && r.coversRange(startsAt, endsAt))) {
      throw StateError('the level has reservations in that period');
    }
    if (deskId != null &&
        reservations.any((r) =>
            r.deskId == deskId && r.coversRange(startsAt, endsAt))) {
      throw StateError('conflict');
    }
    if (_overlapsActive(seatId, officeId, startsAt, endsAt)) {
      throw StateError('conflict');
    }
    _assertMemberFree(myMemberId, startsAt, endsAt, seatId: seatId);
  }

  Reservation _byId(String id) =>
      reservations.firstWhere((r) => r.id == id, orElse: () {
        throw StateError('unknown reservation');
      });

  void _replace(Reservation updated) {
    final i = reservations.indexWhere((r) => r.id == updated.id);
    reservations[i] = updated;
  }

  final bookedForOthers =
      <({String subjectMemberId, String? seatId, String? levelId,
        DateTime startsAt})>[];

  /// #4690 -- a place rented out: a booking of the office or level for the billing customer [customerId].
  Future<String> createRental({
    required String workspaceId,
    required String customerId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    final id = 'res-${_nextId++}';
    reservations.add(
      Reservation(
        id: id,
        workspaceId: workspaceId,
        officeId: officeId,
        levelId: levelId,
        memberId: customerId,
        startsAt: startsAt,
        endsAt: endsAt,
        status: ReservationStatus.reserved,
      ),
    );
    return id;
  }

  @override
  Future<String> createFor({
    required String workspaceId,
    required String subjectMemberId,
    String? seatId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    if ((seatId == null) == (levelId == null)) {
      throw StateError('exactly one of seat or level required');
    }
    if (_overlapsActive(seatId, null, startsAt, endsAt)) {
      throw StateError('conflict');
    }
    _assertMemberFree(subjectMemberId, startsAt, endsAt, seatId: seatId);
    bookedForOthers.add(
      (
        subjectMemberId: subjectMemberId,
        seatId: seatId,
        levelId: levelId,
        startsAt: startsAt,
      ),
    );
    reservations.add(
      Reservation(
        id: 'res-${_nextId++}',
        workspaceId: workspaceId,
        seatId: seatId,
        levelId: levelId,
        memberId: subjectMemberId,
        startsAt: startsAt,
        endsAt: endsAt,
        status: ReservationStatus.reserved,
      ),
    );
    return 'evt-for-${bookedForOthers.length}';
  }

  @override
  Future<void> checkIn(String reservationId) async {
    final r = _byId(reservationId);
    if (r.status != ReservationStatus.reserved) {
      throw StateError('not in reserved state');
    }
    // Presence rule (#408 → #573, migration 0113): 15-minute leeway
    // (one grid step for minute grids), OR the reservation's own
    // workspace day under day-based/hours granularity — being early on
    // your own slot's day is presence. Pinned substrings.
    final at = now();
    var leeway = Reservation.checkInLeeway;
    final step = granularity.stepMinutes;
    if (step != null && step > leeway.inMinutes) {
      leeway = Duration(minutes: step);
    }
    final sameDay = granularity.offersDayWindows &&
        at.year == r.startsAt.year &&
        at.month == r.startsAt.month &&
        at.day == r.startsAt.day;
    if (at.isBefore(r.startsAt.subtract(leeway)) && !sameDay) {
      throw demoBookingRefusal(message: 'check-in window not open yet', code: DkCode.dkk17);
    }
    if (!at.isBefore(r.endsAt)) {
      throw demoBookingRefusal(message: 'check-in window closed', code: DkCode.dkk18);
    }
    // 0079/0119 mirror: stale check-ins complete at their own end;
    // check-ins still RUNNING elsewhere refuse once they reach the
    // configured allowance (#628 — at 1, the historical behavior).
    var running = 0;
    for (final other in reservations
        .where((o) =>
            o.memberId == r.memberId &&
            o.id != r.id &&
            o.status == ReservationStatus.checkedIn)
        .toList()) {
      if (other.endsAt.isAfter(at)) {
        running++;
        if (running >= allowanceFor(r.memberId)) {
          throw demoBookingRefusal(
              message: 'already checked in elsewhere', code: DkCode.dkk20);
        }
        continue;
      }
      _replace(other.copyWith(
          status: ReservationStatus.completed, checkedOutAt: other.endsAt));
    }
    _replace(
      r.copyWith(status: ReservationStatus.checkedIn, checkedInAt: at),
    );
  }

  /// (action, badgeToken, seatId, levelId) of kiosk_act calls (0043/0050).
  final kioskActs = <({
    String action,
    String badgeToken,
    String? seatId,
    String? levelId,
    DateTime? startsAt,
    DateTime? endsAt,
  })>[];

  @override
  Future<KioskIdentity> kioskIdentify({
    required String workspaceId,
    required String badgeToken,
  }) async {
    if (badgeToken == 'bad-badge') {
      throw demoBookingRefusal(message: 'badge not recognized');
    }
    return (name: kioskName, userId: kioskUserId, hasAvatar: kioskHasAvatar);
  }

  /// #616 — what kioskIdentify resolves to; tests flip these to
  /// exercise the receipt's photo path.
  String kioskUserId = 'user-1', kioskName = 'Flo';
  String? kioskMemberId; // #3293: the badge's member; their own booking is no conflict
  bool kioskHasAvatar = false;

  @override
  Future<String> kioskAct({
    required String workspaceId,
    required String badgeToken,
    required String action,
    String? seatId,
    String? levelId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    // The sentinel token models an unknown/revoked badge (kiosk_act's
    // pinned refusal, 0043).
    if (badgeToken == 'bad-badge') {
      throw demoBookingRefusal(message: 'badge not recognized');
    }
    // #430: the one-place trigger refusing a kiosk walk-up while the
    // badge member is active elsewhere — pinned substring.
    if (badgeToken == 'busy-badge') {
      throw demoBookingRefusal(
          message: 'you already have a reservation in that period', code: DkCode.dkk19);
    }
    // #622 — mirror the exclusion constraint for kiosk walk-ups: an
    // ACTIVE reservation by ANOTHER member on the target refuses with
    // the pinned occupancy substring (the badge member's own booking is
    // the check-in path, not a conflict).
    if ((action == 'check_in' || action == 'reserve') &&
        startsAt != null &&
        endsAt != null) {
      // #637: kiosk_act validates through enforce_booking_rules like
      // every other entry point — the wall device offers exactly what
      // will be accepted. A kiosk check-in IS the walk-up flag.
      _enforceBookingRules(startsAt, endsAt, walkUp: action == 'check_in');
      final blocked = reservations.any((r) =>
          r.isActive &&
          r.memberId != (kioskMemberId ?? myMemberId) &&
          ((seatId != null && r.seatId == seatId) ||
              (levelId != null && r.levelId == levelId)) &&
          r.startsAt.isBefore(endsAt) &&
          startsAt.isBefore(r.endsAt));
      if (blocked) {
        throw demoBookingRefusal(message: 'already reserved');
      }
    }
    kioskActs.add((
      action: action,
      badgeToken: badgeToken,
      seatId: seatId,
      levelId: levelId,
      startsAt: startsAt,
      endsAt: endsAt,
    ));
    return 'res-kiosk-${kioskActs.length}';
  }

  @override
  Future<void> checkOut(String reservationId) async {
    final r = _byId(reservationId);
    if (r.status != ReservationStatus.checkedIn) {
      throw StateError('not checked in');
    }
    // #600 complete_check_out: the completed row records the REAL
    // presence — an early same-day check-in (0113) can sit before
    // startsAt, so the window becomes [checkedInAt, now), floored at
    // one minute, never end <= start.
    final at = now();
    var start = r.startsAt;
    final checkedIn = r.checkedInAt;
    if (checkedIn != null && checkedIn.isBefore(start)) start = checkedIn;
    var end = at.isBefore(r.endsAt) ? at : r.endsAt;
    if (!end.isAfter(start)) end = start.add(_shortestStay);
    _replace(r.copyWith(
      status: ReservationStatus.completed,
      checkedOutAt: at,
      startsAt: start,
      endsAt: end,
    ));
  }

  @override
  Future<void> cancel(String reservationId) async {
    final r = _byId(reservationId);
    if (!r.isActive) throw StateError('not cancellable');
    _replace(r.copyWith(status: ReservationStatus.cancelled));
  }

  @override
  Future<void> updateTimes(
    String reservationId, {
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    final i = reservations.indexWhere((r) => r.id == reservationId);
    if (i < 0) throw StateError('unknown reservation');
    final r = reservations[i];
    // update_reservation v2 (0113): a RUNNING booking may only move its
    // end (later than now); anything not active is uneditable.
    if (r.status == ReservationStatus.checkedIn) {
      if (startsAt != r.startsAt) {
        throw demoBookingRefusal(
            message: 'a running booking keeps its start', code: DkCode.dkk31);
      }
      if (!endsAt.isAfter(now())) {
        throw demoBookingRefusal(
            message: 'the new end must lie ahead', code: DkCode.dkk32);
      }
    } else if (r.status != ReservationStatus.reserved) {
      throw demoBookingRefusal(
          message: 'only upcoming reservations can be edited', code: DkCode.dkk33);
    }
    if (_overlapsActive(r.seatId, r.officeId, startsAt, endsAt,
        ignoreId: reservationId)) {
      throw StateError('seat already reserved in that window');
    }
    reservations[i] = r.copyWith(startsAt: startsAt, endsAt: endsAt);
  }

  @override
  Future<SeriesResult> createSeries({
    required String workspaceId,
    String? seatId,
    String? deskId,
    String? officeId,
    String? levelId,
    required DateTime firstStart,
    required DateTime firstEnd,
    required SeriesPattern pattern,
    required DateTime until,
  }) async {
    final seriesId = 'series-${_nextId++}';
    final booked = <DateTime>[];
    final skipped = <DateTime>[];
    final step = pattern == SeriesPattern.weekly ? DateTime.daysPerWeek : 1;
    var start = firstStart;
    var end = firstEnd;
    while (!start.isAfter(until)) {
      final isWeekday = start.weekday <= DateTime.friday;
      if (pattern != SeriesPattern.weekdays || isWeekday) {
        // Seat overlap check for seat series; whole-space fakes lean on
        // the widget-level conflict displays (the server re-checks).
        if (seatId != null && _overlapsActive(seatId, null, start, end)) {
          skipped.add(start);
        } else if (reservations.any((r) =>
            r.memberId == myMemberId &&
            r.isActive &&
            start.isBefore(r.endsAt) &&
            r.startsAt.isBefore(end))) {
          // 0079 trigger mirror: member-busy dates land in the skip
          // report, exactly like target conflicts.
          skipped.add(start);
        } else {
          reservations.add(
            Reservation(
              id: 'res-${_nextId++}',
              workspaceId: workspaceId,
              seatId: seatId,
              deskId: deskId,
              officeId: officeId,
              levelId: levelId,
              memberId: myMemberId,
              startsAt: start,
              endsAt: end,
              status: ReservationStatus.reserved,
              seriesId: seriesId,
              seriesPattern: pattern.name,
            ),
          );
          booked.add(start);
        }
      }
      start = addCalendarDays(start, step);
      end = addCalendarDays(end, step);
    }
    return SeriesResult(seriesId: seriesId, booked: booked, skipped: skipped);
  }

  @override
  Future<SeriesResult> convertToSeries(
    String reservationId, {
    required DateTime start,
    required DateTime end,
    required SeriesPattern pattern,
    required DateTime until,
  }) async {
    // Mirrors convert_to_series (0224): one transaction, and a
    // conversion that books nothing is not a conversion.
    final i = reservations.indexWhere((r) => r.id == reservationId);
    if (i < 0) throw StateError('not your reservation');
    final original = reservations[i];
    if (original.status != ReservationStatus.reserved) {
      throw StateError('only an upcoming reservation can become a repeat');
    }
    if (original.seatId == null) {
      throw StateError('only a seat booking can become a repeat');
    }
    if (original.seriesId != null) {
      throw StateError('this booking is already part of a repeat');
    }

    // The cancel happens first here too, so the series sees the seat and
    // the member as free — exactly as the server's transaction does.
    reservations[i] = original.copyWith(status: ReservationStatus.cancelled);
    // #1562 — the repeat is built from the window the member chose, not
    // from the one that happens to be stored. `convert_to_series` (0256)
    // takes the same pair and defaults it to the stored row.
    final result = await createSeries(
      workspaceId: original.workspaceId,
      seatId: original.seatId,
      firstStart: start,
      firstEnd: end,
      pattern: pattern,
      until: until,
    );
    if (result.booked.isEmpty) {
      // The whole point: roll the cancel back with the refusal, so the
      // member keeps what they had.
      reservations.removeWhere((r) => r.seriesId == result.seriesId);
      reservations[i] = original;
      throw StateError(
          'the repeat could not book any date — your booking is unchanged');
    }
    return result;
  }

  @override
  Future<int> cancelSeries(String seriesId, {DateTime? from}) async {
    var count = 0;
    for (var i = 0; i < reservations.length; i++) {
      final r = reservations[i];
      if (r.seriesId == seriesId &&
          r.status == ReservationStatus.reserved &&
          (from == null || !r.startsAt.isBefore(from))) {
        reservations[i] = r.copyWith(status: ReservationStatus.cancelled);
        count++;
      }
    }
    if (count == 0) throw StateError('nothing to cancel');
    return count;
  }
}

/// A booking's end is exclusive: its last instant is one second before it.
const Duration _lastInstant = Duration(seconds: 1);

/// A booking checked out the moment it began still lasted a minute.
const Duration _shortestStay = Duration(minutes: 1);
