// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #408 — a tap on my own seat: check in, check out, cancel, or ask for the
// booking's deletion. Presence rule: check-in means "I am standing here NOW",
// so the REAL clock decides, never the browsed instant.
import 'package:flutter/widgets.dart' show BuildContext;

import '../../../../core/booking/my_seat_action.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/act_trace.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/bound_reservation.dart' show BoundReservation;
import '../../application/change_reservation.dart';
import '../../domain/booking_success_text.dart';
import '../../domain/own_booking_removal.dart';
import '../../domain/reservation.dart';
import '../booking_trace_points.dart';
import '../widgets/cancel_question.dart';
import '../widgets/invoiced_rental_cancel.dart';
import '../widgets/reservation_detail_sheet.dart'
    show ownBookingRemovalOf, requestBookingDeletion;
import 'seat_action_scope.dart';
import 'seat_tap_features.dart';

/// My own booking [mine] on [seat], acted on through the context it was opened
/// in (#4157). Cancelling a rental that is on an invoice is asked about first.
Future<void> openMySeat(
  SeatActionScope scope,
  Seat seat,
  Reservation mine,
) async {
  final SeatActionScope(:context, :ref, :granularity) = scope;
  final l10n = context.l10n;
  final bound = scope.bind(); // #4157: acts here, or acts nowhere
  if (bound == null) return;
  final now = ref.read(clockProvider).now();
  final leeway = ref.read(bookingWindowsProvider).checkInLeeway;
  final windowOpen = mine.checkInWindowOpen(
    now,
    granularity: granularity,
    leeway: leeway,
  );
  traceMySeatSheet(
    seat: seat,
    mine: mine,
    windowOpen: windowOpen,
    now: now,
    granularity: granularity,
    leeway: leeway,
  );
  final removal = ownBookingRemovalOf(ref, mine); // #2328
  final kept = rentalKeptByBusiness(
    rented: mine.rented,
    manages: ref.read(actsForReservationsProvider),
    // the right by its name: the bookings read it without the enum of the rights
    managesBilling: ref.read(myPermissionsProvider).any((p) => p.name == 'manageBilling'),
  );
  final action = await showMySeatSheet(
    context,
    seat: seat,
    mine: mine,
    now: now,
    cancellable: removal == OwnBookingRemoval.cancel && !kept,
    deletionRequestable: removal == OwnBookingRemoval.requestDeletion,
    granularity: granularity,
  );
  traceMySeatAction(
    mine: mine,
    action: action?.wireName,
    windowOpen: windowOpen,
  );
  if (action == null && context.mounted) {
    taskObserver.step(BookingActions.closeMyReservation); // #1881
  }
  if (action == null || !context.mounted) return;
  if (action == MySeatAction.requestDeletion) {
    await requestBookingDeletion(context, ref, mine, bound: bound);
    return;
  }
  final cancel = action == MySeatAction.cancel ? await _askedToCancel(scope, bound, mine) : null;
  if ((action == MySeatAction.cancel && cancel == null) || !context.mounted) return;
  // #1881 — the attempt before the command, its real answer after.
  final command = myReservationCommand(action);
  final recorded = command == null
      ? null
      : taskObserver.attempt(command.action);
  try {
    await switch (cancel) {
      (goAhead: _, scope: final chosen) => bound.withReservations((r) => cancelReservation(r, mine, scope: chosen)),
      null => bound.perform(action, mine.id),
    };
    if (command != null) recorded?.resolve(command.done);
  } on Object catch (e, st) {
    recorded?.resolveWith(
      errorObservation(
        e,
        refused: ReservationOutcomes.refused,
        unknown: ReservationOutcomes.unknown,
      ),
    );
    // #1030 — the server's own code/message/details/hint, so an action that
    // renders a generic sentence still names its cause.
    ActTrace.booking.failed('reservation-action', e, st, {
      'action': action.wireName,
      'reservation': mine.id,
      'server': ActTrace.serverAnswer(e),
    });
    if (!context.mounted) return;
    // MAPPED, not generic. #186 — the check-in RPC also asserts the workspace
    // is open (migration 0013), and a closed day, a seat taken a second ago and
    // a quota refusal each have their own sentence.
    AppSnack.error(
      context,
      scope.errorText(l10n, e, l10n.workspaceGenericError),
      replace: true,
    );
    // refused: somebody may have been faster, so what the page shows is read again
    invalidateBookingData(ref);
    return;
  }
  // #4157 — a later switch does not make its answer the new context's.
  if (!context.mounted || !await bound.isCurrent()) return;
  invalidateBookingData(ref);
  if (context.mounted) AppSnack.success(context, _done(context, action, seat, mine), replace: true);
  cancel?.goAhead.cancelled();
}

/// What the person answers before their own booking [mine] is cancelled: the go-ahead, and which dates go. Null when they
/// keep it, or when the business on screen is no longer that of [bound], which is said instead of asking.
Future<({CancelGoAhead goAhead, CancelScope scope})?> _askedToCancel(
  SeatActionScope scope,
  BoundReservation bound,
  Reservation mine,
) async {
  final SeatActionScope(:context, :ref) = scope;
  if (!await scope.stillBound(bound) || !context.mounted) return null;
  final goAhead = await askBeforeCancelling(context, mine);
  if (goAhead == null || !context.mounted) return null;
  final repeats = mine.seriesId != null;
  final chosen = goAhead.asked && !repeats
      ? CancelScope.thisOne
      : await CancelScopeQuestion.ask(context, ref, mine, repeats: repeats);
  return chosen == null ? null : (goAhead: goAhead, scope: chosen);
}

/// What a person reads once [action] on their own booking [mine] of [seat] is done.
String _done(BuildContext context, MySeatAction action, Seat seat, Reservation mine) {
  final l10n = context.l10n;
  final name = seat.name.isEmpty ? l10n.planYourSeat : seat.name;
  return switch (action) {
    MySeatAction.checkIn => bookingSuccessText(
      l10n,
      appFormatOf(context),
      checkedIn: true,
      start: mine.startsAt,
      end: mine.endsAt,
      spaceName: name,
    ),
    MySeatAction.checkOut => l10n.bookingCheckedOutOf(name),
    MySeatAction.cancel || MySeatAction.requestDeletion => l10n.reservationCancelledSnack,
  };
}
