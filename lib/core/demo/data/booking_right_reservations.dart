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

import '../../../features/money/domain/space_rental.dart' show RentalPlace, RentalPlaceKind;
import '../../../features/reservations/domain/reservation_refusal.dart';
import '../../../features/reservations/domain/reservation_repository.dart';
import '../../../features/workspace/domain/booking_policies.dart';
import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import 'demo_booking_refusal.dart';
import 'reservation_repository.dart';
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

  ReservationRefused get _refusal => demoBookingRefusal(
    message: 'not allowed to make reservations',
    code: PgCode.insufficientPrivilege,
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
    if (!mayBook()) throw _refusal;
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
      throw demoBookingRefusal(message: 'unknown subject member');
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

  @override
  Future<void> cancel(String reservationId) async {
    final own = reservations
        .any((r) => r.id == reservationId && r.memberId == myMemberId);
    if (!own && !mayActForOthers()) {
      throw demoBookingRefusal(message: 'not your reservation', code: DkCode.dkk29);
    }
    return super.cancel(reservationId);
  }

  /// The kiosk books for the badge's member; the sentinel token models a
  /// badge whose member lacks the right (check-out and the rest are not
  /// bookings).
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

  /// #4690, #4720 -- a place rented out (a level, an office, a table or a seat): booked as the business's own booking
  /// of [place], then held for the billing customer [customerId], who is no member.
  Future<String> rentPlace(
    String workspaceId,
    String customerId,
    RentalPlace place,
    DateTime startsAt,
    DateTime endsAt,
  ) async {
    final id = await super.create(
      workspaceId: workspaceId,
      levelId: place.kind == RentalPlaceKind.level ? place.id : null,
      officeId: place.kind == RentalPlaceKind.office ? place.id : null,
      deskId: place.kind == RentalPlaceKind.desk ? place.id : null,
      seatId: place.kind == RentalPlaceKind.seat ? place.id : null,
      startsAt: startsAt,
      endsAt: endsAt,
    );
    reservations[reservations.length - 1] = reservations.last.copyWith(memberId: customerId);
    return id;
  }
}
