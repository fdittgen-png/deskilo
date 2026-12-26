// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3269 (0661) -- the Demo's reservations refuse a booking from someone who
// does not hold makeReservations, as the server does on every path that
// books for the caller: a single booking, a series, and the kiosk's reserve
// and walk-up for the badge's member. The check is a hook the Demo wires to
// the persona's real permissions; the suite's own fake books freely.
// #3293 adds the two paths that act on someone else's booking: booking for
// another member and cancelling another member's booking need an active
// administrator or owner, as admin_create_reservation_for and
// cancel_reservation require.

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/reservations/domain/reservation_refusal.dart';
import '../../../features/reservations/domain/reservation_repository.dart';
import '../../../features/workspace/domain/booking_policies.dart';
import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import 'demo_booking_refusal.dart';
import 'demo_workspace_domain.dart';
import 'reservation_repository.dart';
import 'reservations/demo_reservation_create.dart';
import 'workspace_repository.dart';

class RightsCheckedReservationRepository extends FakeReservationRepository {
  /// [clock] is the clock the Demo's screens show: a booking is judged "over"
  /// or "not yet open" on it, never on the device's. [space] is the space's own
  /// settings: the limit on bookings held at once is the one its start card
  /// states (#4284).
  RightsCheckedReservationRepository({
    super.actor,
    DateTime Function()? clock,
    this.space,
  }) {
    if (clock != null) now = clock;
  }

  final FakeWorkspaceRepository? space;

  @override
  int allowanceFor(String memberId) {
    final s = space;
    if (s == null) return super.allowanceFor(memberId);
    return BookingPolicies.allowanceFor(
      s.memberOf(memberId)?.maxSimultaneousReservations,
      s.bookingPolicies[s.workspaces.first.id] ?? const BookingPolicies(),
    );
  }

  /// Whether the signed-in member holds makeReservations.
  bool Function() mayBook = () => true;

  /// #3293 — whether the signed-in member is an active administrator or
  /// owner of the space: admin_create_reservation_for books for another
  /// member only for them, and cancel_reservation cancels someone else's
  /// booking only for them.
  bool Function() mayActForOthers = () => true;

  /// #3293 — whether [memberId] is an active member of the space, the
  /// subject admin_create_reservation_for accepts.
  bool Function(String memberId) isActiveMember = (_) => true;

  /// The refusal while a function of the business is off; the Demo wires it, a test that wires none has every function.
  PostgrestException? Function(WorkspaceFeature feature)? refusalOf;

  /// The guest a pass is being sold to, who is booked for although booking for others is off: the sale is its own right.
  String? passGuest;

  /// Throws [refusalOf] a function that is off, in the shape every refusal of a booking has.
  void _require(WorkspaceFeature feature) {
    if (refusalOf?.call(feature) case final off?) {
      throw demoBookingRefusal(message: off.message, code: off.code, details: off.details, cause: off);
    }
  }

  /// A repeat asks the right to book first, then its function.
  void _requireSeries() {
    if (!mayBook()) throw _refusal;
    _require(WorkspaceFeature.seriesBooking);
  }

  /// The server's refusal of a booking by someone without the right to book.
  ReservationRefused get _refusal => demoBookingRefusal(
    message: 'not allowed to make reservations',
    code: DkCode.dkn01,
  );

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
    if (!mayBook()) throw _refusal;
    return super.create(
      workspaceId: workspaceId,
      seatId: seatId,
      deskId: deskId,
      officeId: officeId,
      levelId: levelId,
      startsAt: startsAt,
      endsAt: endsAt,
      checkIn: checkIn,
      requestId: requestId,
    );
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
    _requireSeries();
    return super.createSeries(
      workspaceId: workspaceId,
      seatId: seatId,
      deskId: deskId,
      officeId: officeId,
      levelId: levelId,
      firstStart: firstStart,
      firstEnd: firstEnd,
      pattern: pattern,
      until: until,
    );
  }

  @override
  Future<SeriesResult> convertToSeries(
    String reservationId, {
    required DateTime start,
    required DateTime end,
    required SeriesPattern pattern,
    required DateTime until,
  }) async {
    // asked before the booking is given up for its repeats
    _require(WorkspaceFeature.seriesBooking);
    return super.convertToSeries(reservationId, start: start, end: end, pattern: pattern, until: until);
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
    if (!mayActForOthers()) {
      throw demoBookingRefusal(
        message: 'not an admin of this workspace',
        code: DkCode.dkn01,
      );
    }
    if (!isActiveMember(subjectMemberId)) {
      throw demoBookingRefusal(
        message: 'unknown subject member',
        code: DkCode.dkn04,
      );
    }
    // a whole level is assigned under a function of its own
    if (levelId == null && subjectMemberId != myMemberId && subjectMemberId != passGuest) {
      _require(WorkspaceFeature.bookForOthers);
    }
    return super.createFor(
      workspaceId: workspaceId,
      subjectMemberId: subjectMemberId,
      seatId: seatId,
      levelId: levelId,
      startsAt: startsAt,
      endsAt: endsAt,
    );
  }

  /// Refuses a change of somebody else's booking by who does not run the desk, as the server does.
  void _ownOrDesk(String reservationId) {
    final own = reservations
        .any((r) => r.id == reservationId && r.memberId == myMemberId);
    if (!own && !mayActForOthers()) {
      throw demoBookingRefusal(message: 'not your reservation', code: DkCode.dkk29);
    }
  }

  @override
  Future<void> cancel(String reservationId) async {
    _ownOrDesk(reservationId);
    return super.cancel(reservationId);
  }

  @override
  Future<void> updateTimes(String reservationId, {required DateTime startsAt, required DateTime endsAt}) async {
    _ownOrDesk(reservationId);
    return super.updateTimes(reservationId, startsAt: startsAt, endsAt: endsAt);
  }

  @override
  Future<void> movePlace(
    String reservationId, {
    required String seatId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    _ownOrDesk(reservationId);
    return super.movePlace(reservationId, seatId: seatId, startsAt: startsAt, endsAt: endsAt);
  }

  /// The kiosk books for the badge's member; the sentinel token models a
  /// badge whose member lacks the right (check-out and the rest are not
  /// bookings).
  @override
  Future<KioskAnswer> kioskAct({
    required String workspaceId,
    required String badgeToken,
    required String action,
    String? seatId,
    String? levelId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    if (badgeToken == 'no-right-badge' &&
        (action == 'reserve' || action == 'check_in')) {
      throw _refusal;
    }
    return super.kioskAct(
      workspaceId: workspaceId,
      badgeToken: badgeToken,
      action: action,
      seatId: seatId,
      levelId: levelId,
      startsAt: startsAt,
      endsAt: endsAt,
    );
  }

  /// #4690, #4720 -- a place rented out (a level, an office, a table or a seat, by the one id [place] gives), held for
  /// the billing customer [customerId], who is no member. A refused
  /// booking is raised as the server's rental does, with its code: a place taken then by the exclusion's own.
  Future<String> rentPlace(
    String workspaceId,
    String customerId,
    ({String? levelId, String? officeId, String? deskId, String? seatId}) place,
    DateTime startsAt,
    DateTime endsAt,
  ) async {
    try {
      return DemoReservationCreate(this).create((
        workspaceId: workspaceId,
        levelId: place.levelId,
        officeId: place.officeId,
        deskId: place.deskId,
        seatId: place.seatId,
        startsAt: startsAt,
        endsAt: endsAt,
        checkIn: false,
        requestId: null,
      ), rentedFor: customerId);
    } on ReservationRefused catch (e, st) {
      Error.throwWithStackTrace(
        PostgrestException(message: '$e', code: e.refusal.code ?? PgCode.exclusionViolation),
        st,
      );
    } on StateError catch (e, st) {
      // the Demo's bookings raise a place taken at that time as a state error, the server as the exclusion
      Error.throwWithStackTrace(PostgrestException(message: e.message, code: PgCode.exclusionViolation), st);
    }
  }
}
