// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the wall device: a badge identified, and the act it asks (kiosk_act, 0043/0050), validated through the same
// booking contract as every other entry point (#637).
import '../../../codes/dk_code.dart';
import '../demo_booking_refusal.dart';
import 'demo_reservation_book.dart';
import 'demo_reservation_rules.dart';
import 'demo_reservations_domain.dart';

/// What a badge asks at the wall device: the port's kioskAct, as one value.
typedef DemoKioskAsk = ({
  String workspaceId,
  String badgeToken,
  String action,
  String? seatId,
  String? levelId,
  DateTime? startsAt,
  DateTime? endsAt,
});

class DemoReservationKiosk {
  DemoReservationKiosk(this._b);

  final DemoReservationBook _b;

  KioskIdentity identify(String badgeToken) {
    _refuseUnknown(badgeToken);
    return (
      name: _b.kioskName,
      userId: _b.kioskUserId,
      hasAvatar: _b.kioskHasAvatar,
    );
  }

  /// Performs what the badge asks and answers with the booking; nothing booked at the demo's tablet waits for a decision.
  KioskAnswer act(DemoKioskAsk ask) {
    _refuseUnknown(ask.badgeToken);
    // #430: the one-place trigger refusing a kiosk walk-up while the badge member is active elsewhere -- pinned
    // substring.
    if (ask.badgeToken == 'busy-badge') {
      throw demoOnePlaceRefusal(
        _b.allowanceFor(_b.kioskMemberId ?? _b.myMemberId),
      );
    }
    final startsAt = ask.startsAt;
    final endsAt = ask.endsAt;
    if ((ask.action == 'check_in' || ask.action == 'reserve') &&
        startsAt != null &&
        endsAt != null) {
      _guard(ask, startsAt, endsAt);
    }
    _b.kioskActs.add((
      action: ask.action,
      badgeToken: ask.badgeToken,
      seatId: ask.seatId,
      levelId: ask.levelId,
      startsAt: startsAt,
      endsAt: endsAt,
    ));
    return (reservationId: 'res-kiosk-${_b.kioskActs.length}', pending: false);
  }

  /// The sentinel token models an unknown/revoked badge (the refusal of kiosk_act and kiosk_identify).
  void _refuseUnknown(String badgeToken) {
    if (badgeToken == 'bad-badge') {
      throw demoBookingRefusal(
        message: 'badge not recognized',
        code: DkCode.dkk47,
      );
    }
  }

  /// #637: kiosk_act validates through enforce_booking_rules like every other entry point -- the wall device offers
  /// exactly what will be accepted; a kiosk check-in IS the walk-up flag. #622: an ACTIVE reservation by ANOTHER
  /// member on the target refuses with the pinned occupancy substring.
  void _guard(DemoKioskAsk ask, DateTime startsAt, DateTime endsAt) {
    _b.enforceBookingRules(startsAt, endsAt, walkUp: ask.action == 'check_in');
    final blocked = demoKioskBlocked(
      _b.reservations,
      _b.kioskMemberId ?? _b.myMemberId,
      seatId: ask.seatId,
      levelId: ask.levelId,
      start: startsAt,
      end: endsAt,
    );
    if (blocked) {
      throw demoBookingRefusal(message: 'already reserved');
    }
  }
}
