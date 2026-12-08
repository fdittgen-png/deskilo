// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo's reservations as a book: the rows, the request claims and the settings a test turns (the
// server's booking rules it mirrors), with the rules asked of that state. The repository extends it, so a test sets
// these on the repository as before; the units under reservations/ act on it.
import '../../../codes/dk_code.dart';
import '../demo_booking_refusal.dart';
import '../fixture_clock.dart';
import 'demo_reservation_rules.dart';
import 'demo_reservations_domain.dart';

class DemoReservationBook {
  /// [actor] -- #1565: the signed-in member, READ on every call instead of captured once. Demo passes its fixture's
  /// active member, so a persona switch re-attributes the bookings that follow it; the suite's own tests keep the
  /// fixed [myMemberId].
  DemoReservationBook({String myMemberId = 'member-1', this._actor})
    : _fixedMemberId = myMemberId;

  final String _fixedMemberId;
  final String Function()? _actor;

  /// Whose booking create stamps, and whose conflicts it checks.
  String get myMemberId => _actor?.call() ?? _fixedMemberId;

  final reservations = <Reservation>[];
  var _nextId = 1;

  /// The next id under [prefix]: reservations and series share one counter.
  String nextId(String prefix) => '$prefix-${_nextId++}';

  /// #1135 -- how many times create was ENTERED, refused or not.
  ///
  /// Counting rows cannot tell "the app never asked" from "the app asked and the server said no", and that
  /// distinction is the whole point of the fix: a request that cannot succeed must not leave the device.
  int createCalls = 0;

  /// The workspace granularity the SERVER would read (#573): the fake mirrors the canonical walk-up snap-back and the
  /// same-day presence rule only when a test sets a day-based/hours granularity.
  BookingGranularity granularity = BookingGranularity.flexible;

  /// Mirror of booking_rules.allow_past_bookings (#600) -- OFF like the server default; tests flip it to exercise
  /// the backfill path.
  bool allowPastBookings = false;

  /// Mirror of booking_rules.outside_hours_mode (#624, four-valued since #634) -- charged like the server's absent
  /// default. Only the refusing modes are mirrored here (creation-side); the free/charged counting is quota math and
  /// lives server-side.
  OutsideHoursMode outsideHoursMode = OutsideHoursMode.charged;

  /// The fake's clock -- defaults to [kTestNow], matching the FixedClock the standard overrides install (#408: the
  /// check-in window enforcement must agree with the seeded times).
  DateTime Function() now = () => kTestNow;

  /// Mirror of `member_simultaneous_allowance` (#628, migration 0119): how many overlapping active reservations one
  /// member may hold. 1 is the server's fallback and the historical one-place-at-a-time (#412); tests raise it to
  /// exercise the configured allowance.
  int simultaneousAllowance = BookingPolicies.defaultSimultaneous;
  int allowanceFor(String memberId) =>
      simultaneousAllowance; // #4284: a Demo space follows its own policy
  final resourceSeatIds =
      <String>{}; // #2631: rooms/parking are no places (seat_is_resource)

  /// Mirrors `sweep_day_end` (0075): with the workspace flag on, any fetch first completes past reservations nobody
  /// checked in or out. The server gates on `feature_flags.autoCheckInOut`; tests flip this bool instead.
  bool autoCheckInOut = false;

  /// #1848 -- a test that proves the unavailable state: every window read fails until it is switched off.
  bool failWindowReads = false;

  /// #1855 -- the claims create recorded, by request id.
  final claims = <String, ({String digest, String reservationId})>{};

  /// #1855 -- the request id the last claiming create carried.
  String? lastRequestId;

  /// #1855 -- the next create books and then throws a transport failure, so the caller holds an intent whose outcome
  /// it does not know.
  bool failNextCreateTransport = false;

  /// #1855 -- how many times the outcome of a request was asked.
  int outcomeCalls = 0;

  final bookedForOthers =
      <
        ({
          String subjectMemberId,
          String? seatId,
          String? levelId,
          DateTime startsAt,
        })
      >[];

  /// (action, badgeToken, seatId, levelId) of kiosk_act calls (0043/0050).
  final kioskActs =
      <
        ({
          String action,
          String badgeToken,
          String? seatId,
          String? levelId,
          DateTime? startsAt,
          DateTime? endsAt,
        })
      >[];

  /// #616 -- what kioskIdentify resolves to; tests flip these to exercise the receipt's photo path.
  String kioskUserId = 'user-1', kioskName = 'Flo';
  String?
  kioskMemberId; // #3293: the badge's member; their own booking is no conflict
  bool kioskHasAvatar = false;

  /// The booking contract ([demoEnforceBookingRules]) under this book's settings and clock.
  void enforceBookingRules(
    DateTime startsAt,
    DateTime endsAt, {
    required bool walkUp,
  }) => demoEnforceBookingRules(
    startsAt,
    endsAt,
    walkUp: walkUp,
    now: now(),
    allowPast: allowPastBookings,
    mode: outsideHoursMode,
  );

  /// One place at a time (#412, `enforce_one_place` v2): a member whose ACTIVE reservations already cover the window
  /// [allowanceFor] times over cannot take another -- pinned substring, like the server.
  void assertMemberFree(
    String memberId,
    DateTime start,
    DateTime end, {
    String? seatId,
  }) {
    if (resourceSeatIds.contains(seatId)) return;
    if (demoMemberBusy(
          reservations,
          memberId,
          start,
          end,
          resources: resourceSeatIds,
        ) >=
        allowanceFor(memberId)) {
      throw demoBookingRefusal(
        message: 'you already have a reservation in that period',
        code: DkCode.dkk19,
      );
    }
  }

  /// The exclusion constraint ([demoOverlapsActive]) over this book's rows.
  bool overlapsActive(
    String? seatId,
    String? officeId,
    DateTime start,
    DateTime end, {
    String? ignoreId,
  }) => demoOverlapsActive(
    reservations,
    seatId: seatId,
    officeId: officeId,
    start: start,
    end: end,
    ignoreId: ignoreId,
  );

  Reservation byId(String id) => reservations.firstWhere(
    (r) => r.id == id,
    orElse: () {
      throw StateError('unknown reservation');
    },
  );

  void replace(Reservation updated) {
    reservations[reservations.indexWhere((r) => r.id == updated.id)] = updated;
  }
}
