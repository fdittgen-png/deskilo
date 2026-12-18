// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #687 — THE tap on a seat, dispatched: nothing before the opening days load
// (#1301 S4), nothing on a closed day (#186), the seat's day where several
// bookings share it (#903), then by the seat's state: unblock it, book it or
// walk up to it, act on my own booking, or on someone else's.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/reservation.dart';
import '../../domain/seat_state_logic.dart';
import '../../domain/upcoming_on_seat.dart';
import '../booking_trace_points.dart';
import 'blocked_seat_tap.dart';
import 'free_stretch_offer.dart';
import 'my_seat_tap.dart';
import 'others_booking_tap.dart';
import 'seat_action_scope.dart';
import 'seat_day_tap.dart';
import 'seat_tap_features.dart';
import 'seat_tap_rules.dart';

/// What the hub knows of the day a tap lands on.
typedef SeatTapDay = ({
  bool availabilityKnown,
  bool Function(DateTime at) isOpenAt,
});

/// Dispatches a tap on the seat of [at] in [plan]; [openSheet] opens the
/// booking sheet the hub offers.
Future<void> tapSeat(
  SeatActionScope scope,
  FloorPlan plan,
  SeatTapAt at, {
  required SeatTapDay day,
  required SeatSheetOpener openSheet,
}) async {
  final SeatActionScope(:context, :ref, :isLive) = scope;
  final l10n = context.l10n;
  final seat = at.seat;
  // #1301 S4 — before the opening days load, a closed day would take the tap
  // and only the server's refusal would say otherwise. Say so, open nothing.
  if (!day.availabilityKnown) {
    AppSnack.info(context, l10n.planAvailabilityLoading, replace: true);
    return;
  }
  // Closed day (#186): no sheet at all — the server would reject any booking
  // touching it (`assert_workspace_open`, migration 0013).
  if (!day.isOpenAt(at.window.start)) {
    traceClosedDay(seat, at.window.start);
    AppSnack.info(context, l10n.planClosedDay, replace: true);
    return;
  }
  final myMemberId = ref.read(myMemberProvider).value?.id;
  if (myMemberId == null) traceMemberIdentityMissing(seat);
  if (await seatDayHandled(
    scope,
    plan,
    at,
    myMemberId: myMemberId,
    openSheet: openSheet,
  )) {
    return;
  }
  if (!context.mounted) return;
  // #687 — LIVE judges the seat at THIS INSTANT, browsing across the window: a
  // seat empty now but booked at 16:00 must still seat the person in front of
  // it, and the booking sheet caps the stay at 16:00.
  final now = ref.read(clockProvider).now();
  final state = tappedSeatState(
    plan,
    at,
    live: isLive,
    myMemberId: myMemberId,
    now: now,
  );
  traceSeatTap(
    seat: seat,
    state: state,
    live: isLive,
    granularity: scope.granularity,
    member: myMemberId,
  );
  switch (state) {
    case SeatState.blocked:
      if (scope.managesSeatBlocks) {
        await openBlockedSeat(scope, seat);
      } else {
        AppSnack.info(context, l10n.planSeatBlocked, replace: true);
      }
    case SeatState.free:
      // #3817 — free now, booked by this person for later today.
      final later = myUpcomingOnSeat(
        at.reservations,
        seatId: seat.id,
        memberId: myMemberId,
        now: ref.read(clockProvider).now(),
        dateOf:
            ref.read(readyWorkspaceContextProvider)?.calendar.dateOf ??
            DateUtils.dateOnly,
      );
      if (isLive && later != null) return openMySeat(scope, seat, later);
      // #2016 — a live free-seat tap OFFERS the walk-up; checking in now is
      // the member's explicit choice in the sheet.
      await openSheet(at, offerWalkUp: isLive);
    case SeatState.mine:
      final mine = _covering(scope, plan, at);
      // #687 — MANAGEMENT, not just visibility: check in, check out, cancel.
      if (mine != null) {
        await openMySeat(scope, seat, mine);
      } else {
        traceCoveringReservationMissing(seat: seat, state: state, live: isLive);
      }
    case SeatState.reserved:
    case SeatState.occupied:
      final other = _covering(scope, plan, at);
      if (other == null) return;
      // #5231 — browsing a window the seat is only partly taken in: the
      // free part the gate accepts is offered beside the holder.
      final free = isLive
          ? null
          : freeStretchOffer(
              ref,
              (
                plan: plan,
                seat: seat,
                reservations: at.reservations,
                from: at.window.start,
                to: at.window.end,
              ),
              (window) => openSheet((
                plan: plan,
                seat: seat,
                reservations: at.reservations,
                window: window,
              )),
            );
      await openOthersBooking(scope, seat, other, state, reserveFree: free);
  }
}

/// The reservation the tap is ABOUT, resolved the same way the state was: at
/// the instant while live, across the window while browsing.
Reservation? _covering(SeatActionScope scope, FloorPlan plan, SeatTapAt at) =>
    reservationCovering(
      plan: plan,
      seat: at.seat,
      reservations: at.reservations,
      liveAt: scope.isLive ? scope.ref.read(clockProvider).now() : null,
      from: at.window.start,
      to: at.window.end,
    );
