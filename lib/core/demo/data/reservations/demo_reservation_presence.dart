// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a reservation's life after its creation: the check-in, the check-out, the cancel, the move of its times and
// the move of its place, as the server's RPCs allow them.
import '../../../codes/dk_code.dart';
import '../demo_booking_refusal.dart';
import 'demo_reservation_book.dart';
import 'demo_reservation_rules.dart';
import 'demo_reservations_domain.dart';

class DemoReservationPresence {
  DemoReservationPresence(this._b);

  final DemoReservationBook _b;

  void checkIn(String reservationId) {
    final r = _b.byId(reservationId);
    if (r.status != ReservationStatus.reserved) {
      throw StateError('not in reserved state');
    }
    final at = _b.now();
    demoCheckInWindow(r, at, _b.granularity);
    // 0079/0119 mirror: stale check-ins complete at their own end; check-ins still RUNNING elsewhere refuse once they
    // reach the configured allowance (#628 -- at 1, the historical behavior).
    var running = 0;
    final others = _b.reservations
        .where(
          (o) =>
              o.memberId == r.memberId &&
              o.id != r.id &&
              o.status == ReservationStatus.checkedIn,
        )
        .toList();
    for (final other in others) {
      if (other.endsAt.isAfter(at)) {
        running++;
        if (running >= _b.allowanceFor(r.memberId)) {
          throw demoBookingRefusal(
            message: 'already checked in elsewhere',
            code: DkCode.dkk20,
          );
        }
        continue;
      }
      _b.replace(
        other.copyWith(
          status: ReservationStatus.completed,
          checkedOutAt: other.endsAt,
        ),
      );
    }
    _b.replace(
      r.copyWith(status: ReservationStatus.checkedIn, checkedInAt: at),
    );
  }

  void checkOut(String reservationId) {
    final r = _b.byId(reservationId);
    if (r.status != ReservationStatus.checkedIn) {
      throw StateError('not checked in');
    }
    final at = _b.now();
    final stay = demoCheckedOutWindow(r, at);
    _b.replace(
      r.copyWith(
        status: ReservationStatus.completed,
        checkedOutAt: at,
        startsAt: stay.start,
        endsAt: stay.end,
      ),
    );
  }

  void cancel(String reservationId) {
    final r = _b.byId(reservationId);
    if (!r.isActive) throw StateError('not cancellable');
    _b.replace(r.copyWith(status: ReservationStatus.cancelled));
  }

  void updateTimes(String reservationId, DateTime startsAt, DateTime endsAt) {
    final i = _b.reservations.indexWhere((r) => r.id == reservationId);
    if (i < 0) throw StateError('unknown reservation');
    final r = _b.reservations[i];
    // update_reservation v2 (0113): a RUNNING booking may only move its end (later than now); anything not active is
    // uneditable.
    if (r.status == ReservationStatus.checkedIn) {
      if (startsAt != r.startsAt) {
        throw demoBookingRefusal(
          message: 'a running booking keeps its start',
          code: DkCode.dkk31,
        );
      }
      if (!endsAt.isAfter(_b.now())) {
        throw demoBookingRefusal(
          message: 'the new end must lie ahead',
          code: DkCode.dkk32,
        );
      }
    } else if (r.status != ReservationStatus.reserved) {
      throw demoBookingRefusal(
        message: 'only upcoming reservations can be edited',
        code: DkCode.dkk33,
      );
    }
    if (_b.overlapsActive(
      r.seatId,
      r.officeId,
      startsAt,
      endsAt,
      ignoreId: reservationId,
    )) {
      throw StateError('seat already reserved in that window');
    }
    _b.reservations[i] = r.copyWith(startsAt: startsAt, endsAt: endsAt);
  }

  /// Moves the member's booking still to come to [seatId] (and, when given, to the window [startsAt]–[endsAt]) as
  /// `move_reservation` does: the same booking, its id kept. Refuses a started booking (DKK43), one no longer reserved
  /// (DKK33), a window the booking rules refuse, a seat another booking holds then (DKK26) and a window the member is
  /// already booked in (DKK19), leaving the booking as it was.
  void movePlace(
    String reservationId, {
    required String seatId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) {
    final r = _b.byId(reservationId);
    if (r.status == ReservationStatus.checkedIn ||
        (r.status == ReservationStatus.reserved &&
            !r.startsAt.isAfter(_b.now()))) {
      throw demoBookingRefusal(
        message: 'a booking that has started keeps its place',
        code: DkCode.dkk43,
      );
    }
    if (r.status != ReservationStatus.reserved) {
      throw demoBookingRefusal(
        message: 'only upcoming reservations can be edited',
        code: DkCode.dkk33,
      );
    }
    final start = startsAt ?? r.startsAt;
    final end = endsAt ?? r.endsAt;
    _b.enforceBookingRules(start, end, walkUp: false);
    if (_b.overlapsActive(seatId, null, start, end, ignoreId: reservationId)) {
      throw demoBookingRefusal(
        message: 'the place is already reserved in that period',
        code: DkCode.dkk26,
        details: {'taken': 'place'},
      );
    }
    // The booking itself is not counted against the member: it is the one that moves.
    final others = _b.reservations.where((o) => o.id != reservationId);
    final allowance = _b.allowanceFor(r.memberId);
    if (!_b.resourceSeatIds.contains(seatId) &&
        demoMemberBusy(
              others,
              r.memberId,
              start,
              end,
              resources: _b.resourceSeatIds,
            ) >=
            allowance) {
      throw demoOnePlaceRefusal(allowance);
    }
    _b.replace(
      r.copyWith(
        seatId: seatId,
        deskId: null,
        officeId: null,
        levelId: null,
        startsAt: start,
        endsAt: end,
      ),
    );
  }
}
