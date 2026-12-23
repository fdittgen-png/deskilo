// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a booking's own member may do with it now, and what the business may do
// with a place it rented out: the one rule the booking's detail sheet
// (ReservationDetailSheet) and the desk calendar's pane (DeskBookingPane) both
// read, so they offer the same actions for the same state.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/time/clock.dart';
import '../../domain/own_booking_removal.dart';
import '../../domain/reservation.dart';
import '../seat_tap/seat_tap_features.dart';
import 'reservation_detail_actions.dart';
import 'reservation_detail_sheet.dart' show ownBookingRemovalOf;

/// What the person looking at a booking may do with it now.
typedef OwnBookingOffers = ({
  bool editable,
  bool movable,
  bool cancellable,
  bool extendable,
  bool endEarlyable,
  bool deletionRequestable,
});

/// #3843 — the one rule for what [r]'s own member ([mine]) may do with it,
/// read by the booking's sheet and by the desk calendar's pane. The actions
/// belong to the owner of a still-upcoming booking; a PAST or already
/// CHECKED-IN one is never deleted directly (#492) — deleting it becomes a
/// REQUEST an owner/admin validates. #574 — a RUNNING booking may still grow
/// to a later canonical edge; #638 — and may SHRINK to an earlier one ahead
/// of now. A rental belongs to its customer, who often has no account: whoever
/// acts on reservations for the business cancels it here. Its place and times
/// stay as rented, so nothing else is offered to them.
OwnBookingOffers ownBookingOffers(
  WidgetRef ref,
  Reservation r,
  ReservationDetailActions actions, {
  required bool mine,
}) {
  final now = ref.read(clockProvider).now();
  // #2328 — the same rule the plan's "your seat" sheet reads.
  final removal = ownBookingRemovalOf(ref, r);
  final running =
      mine && r.status == ReservationStatus.checkedIn && r.endsAt.isAfter(now);
  final rentedOut = r.rented && ref.watch(actsForReservationsProvider);
  return (
    // #4814 -- edited only while still to come; cancelled also when started, by whoever decides such requests
    editable:
        mine && removal == OwnBookingRemoval.cancel && r.startsAt.isAfter(now),
    // Moved in one step while still to come; the plan picker offers seats, so a seat's booking
    movable:
        mine &&
        removal == OwnBookingRemoval.cancel &&
        r.startsAt.isAfter(now) &&
        r.seatId != null,
    cancellable: (mine || rentedOut) && removal == OwnBookingRemoval.cancel,
    extendable: running && actions.laterEndFor(r) != null,
    endEarlyable: running && actions.earlierEndFor(r, now) != null,
    deletionRequestable: mine && removal == OwnBookingRemoval.requestDeletion,
  );
}
