// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What may be done with a booking now, by the person it belongs to and by whoever runs the desk: the one rule the booking's
// detail sheet (ReservationDetailSheet) and the desk calendar's pane (DeskBookingPane) both read, so they offer the same
// acts for the same state.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/time/clock.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/own_booking_removal.dart';
import '../../domain/reservation.dart';
import '../seat_tap/seat_tap_features.dart';
import 'reservation_detail_actions.dart';
import 'reservation_detail_sheet.dart' show ownBookingRemovalOf;

/// What the person looking at a booking may do with it now.
typedef BookingOffers = ({
  bool editable,
  bool movable,
  bool cancellable,
  bool extendable,
  bool endEarlyable,
  bool deletionRequestable,
  BookingHeld? held,
});

/// Why a booking still to come or running offers no other time now.
enum BookingHeld {
  /// A decision is pending on it: it keeps its place and times until then.
  waiting,

  /// A whole space whose bookings need an approval: more time is a new booking.
  needsApproval;

  /// The sentence for it, the one the server's refusal is told in.
  String words(AppLocalizations l10n) => switch (this) {
    waiting => l10n.bookingAwaitingDecisionKeepsPlace,
    needsApproval => l10n.bookingSpaceNeedsApprovalNotMoved,
  };
}

/// The one rule for what the person looking at [r] may do with it: its own member ([mine]), or whoever acts on reservations
/// for the business ([manages], actsForReservationsProvider). The desk changes the time and the place of somebody else's
/// booking and cancels it by the rules for one's own. Asking for a deletion stays with the member: the desk decides such
/// requests.
///
/// A booking still to come is changed and cancelled; one that has started is cancelled only by whoever decides deletion
/// requests, and a running one may grow to a later end or shrink to an earlier one ahead of now. A rental of somebody else
/// is only cancelled: its place and its times stay as they were rented.
BookingOffers bookingOffers(
  WidgetRef ref,
  Reservation r,
  ReservationDetailActions actions, {
  required bool mine,
  required bool manages,
}) {
  final now = ref.read(clockProvider).now();
  // #2328 — the same rule the plan's "your seat" sheet reads.
  final cancels = ownBookingRemovalOf(ref, r) == OwnBookingRemoval.cancel;
  final changes = mine || (manages && !r.rented);
  // still to come or running, so a time could change
  final open = changes && r.isActive && r.endsAt.isAfter(now);
  final held = !open
      ? null
      : ref.watch(waitingBookingIdsProvider).contains(r.id)
      ? BookingHeld.waiting
      : r.seatId == null && ref.watch(spacesNeedApprovalProvider)
      ? BookingHeld.needsApproval
      : null;
  final toCome = open && cancels && held == null && r.startsAt.isAfter(now);
  final running = open && r.status == ReservationStatus.checkedIn;
  return (
    editable: toCome,
    // the plan picker offers seats, so a seat's booking
    movable: toCome && r.seatId != null,
    cancellable: (mine || manages) && cancels,
    extendable: running && held == null && actions.laterEndFor(r) != null,
    // a whole space may still end earlier; one that waits stays as it is asked for
    endEarlyable: running && held != BookingHeld.waiting && actions.earlierEndFor(r, now) != null,
    deletionRequestable: mine && ownBookingRemovalOf(ref, r) == OwnBookingRemoval.requestDeletion,
    held: held,
  );
}
