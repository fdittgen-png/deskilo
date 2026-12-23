// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a booking created, as create_reservation does it: a pipeline of steps over the book. The request's claim
// answers a repeat; the target, the booking contract and the place are validated; the booking is persisted and
// answered. A booking made for someone else (createFor) takes the same place checks.
import 'demo_reservation_book.dart';
import 'demo_reservation_rules.dart';
import 'demo_reservations_domain.dart';

class DemoReservationCreate {
  DemoReservationCreate(this._b);

  final DemoReservationBook _b;

  /// Books what [ask] asks for the signed-in member, or as a rental for the billing customer [rentedFor]. A rental is
  /// not held to the bookings the member or the customer already has then, as the server's is not.
  String create(DemoBookingAsk ask, {String? rentedFor}) {
    _b.createCalls++;
    final digest = demoBookingDigest(ask);
    final claimed = _claimed(ask.requestId, digest);
    if (claimed != null) return claimed;
    demoOneTarget(ask);
    // #637: the ONE contract, the same one kioskAct asks.
    _b.enforceBookingRules(ask.startsAt, ask.endsAt, walkUp: ask.checkIn);
    return _persist(ask, _place(ask, rentedFor), digest, rentedFor);
  }

  /// #1855 -- the server's claim (0214/0350) mirrored: the same request id with the same payload returns the original
  /// booking; another payload under the same id is refused by name.
  String? _claimed(String? requestId, String digest) {
    final claim = requestId == null ? null : _b.claims[requestId];
    if (claim == null) return null;
    if (claim.digest != digest) {
      throw StateError('that request id was used for a different booking');
    }
    return claim.reservationId;
  }

  /// The start the booking takes once its place is free. #573 -- a day-based walk-up check-in books the SLOT the
  /// chosen end belongs to: the start snaps back; if the early slot part is taken, ONE retry anchors at now()
  /// (mirroring create_reservation v9).
  DateTime _place(DemoBookingAsk ask, String? rentedFor) {
    final canon = ask.checkIn && _b.granularity.isDayBased
        ? demoCanonicalWalkupStart(_b.granularity, ask.startsAt, ask.endsAt)
        : null;
    if (canon == null || !canon.isBefore(ask.startsAt)) {
      _free(ask, ask.startsAt, rentedFor);
      return ask.startsAt;
    }
    try {
      _free(ask, canon, rentedFor);
      return canon;
      // The retry below IS the handling: the snapped window is one the rules refuse, so it is tried again from now.
      // There is no fault to report.
    } catch (e, st) {
      final now = _b.now();
      if (!canon.isBefore(now) || !now.isBefore(ask.endsAt)) {
        Error.throwWithStackTrace(e, st);
      }
      _free(ask, now, rentedFor);
      return now;
    }
  }

  /// The target is free from [startsAt] to the asked end, and so is the member unless it is a rental.
  void _free(DemoBookingAsk ask, DateTime startsAt, String? rentedFor) {
    final end = ask.endsAt;
    final all = _b.reservations;
    if (ask.levelId != null &&
        all.any(
          (r) => r.levelId == ask.levelId && r.coversRange(startsAt, end),
        )) {
      throw StateError('the level has reservations in that period');
    }
    if (ask.deskId != null &&
        all.any(
          (r) => r.deskId == ask.deskId && r.coversRange(startsAt, end),
        )) {
      throw StateError('conflict');
    }
    if (_b.overlapsActive(ask.seatId, ask.officeId, startsAt, end)) {
      throw StateError('conflict');
    }
    if (rentedFor == null) _b.assertMemberFree(_b.myMemberId, startsAt, end, seatId: ask.seatId);
  }

  /// Writes the booking down, held by [rentedFor] when it is a rental, and answers its id.
  String _persist(DemoBookingAsk ask, DateTime startsAt, String digest, String? rentedFor) {
    final reservation = Reservation(
      id: _b.nextId('res'),
      workspaceId: ask.workspaceId,
      seatId: ask.seatId,
      deskId: ask.deskId,
      officeId: ask.officeId,
      levelId: ask.levelId,
      memberId: rentedFor ?? _b.myMemberId,
      rented: rentedFor != null,
      startsAt: startsAt,
      endsAt: ask.endsAt,
      status: ask.checkIn
          ? ReservationStatus.checkedIn
          : ReservationStatus.reserved,
      checkedInAt: ask.checkIn ? _b.now() : null,
    );
    _b.reservations.add(reservation);
    final requestId = ask.requestId;
    if (requestId != null) {
      _b.claims[requestId] = (digest: digest, reservationId: reservation.id);
      _b.lastRequestId = requestId;
    }
    if (_b.failNextCreateTransport) {
      // Booked -- and the answer is lost on the way back. The wording is what `isTransientNetworkFailure` recognises
      // (no dart:io here: the Demo backend also runs on the web).
      _b.failNextCreateTransport = false;
      throw StateError('connection reset by peer');
    }
    return reservation.id;
  }

  /// A booking made for [subjectMemberId] on a seat or a level: its event's id.
  String createFor(
    String workspaceId,
    String subjectMemberId, {
    String? seatId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) {
    if ((seatId == null) == (levelId == null)) {
      throw StateError('exactly one of seat or level required');
    }
    // #4842: admin_create_reservation_for asks the same booking contract (never a walk-up).
    _b.enforceBookingRules(startsAt, endsAt, walkUp: false);
    if (_b.overlapsActive(seatId, null, startsAt, endsAt)) {
      throw StateError('conflict');
    }
    _b.assertMemberFree(subjectMemberId, startsAt, endsAt, seatId: seatId);
    _b.bookedForOthers.add((
      subjectMemberId: subjectMemberId,
      seatId: seatId,
      levelId: levelId,
      startsAt: startsAt,
    ));
    _b.reservations.add(
      Reservation(
        id: _b.nextId('res'),
        workspaceId: workspaceId,
        seatId: seatId,
        levelId: levelId,
        memberId: subjectMemberId,
        startsAt: startsAt,
        endsAt: endsAt,
        status: ReservationStatus.reserved,
      ),
    );
    return 'evt-for-${_b.bookedForOthers.length}';
  }
}
