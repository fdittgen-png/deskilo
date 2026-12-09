// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../plan/domain/floor_plan.dart';
import '../../plan/domain/half_day_windows.dart';
import '../../plan/domain/seat.dart';
import '../../workspace/domain/booking_granularity.dart';
import '../domain/reservation.dart';
import 'seat_tap/seat_action_scope.dart';
import 'seat_tap/seat_booking_sheet.dart';
import 'seat_tap/seat_tap.dart';

/// ACTING ON A SEAT (#687), lifted out of the Reserve hub.
///
/// This is the Plan tab's job, ported when that tab was deleted: tap a
/// seat and get the right thing — book it, walk up to it, check in or
/// out of your own, act on someone else's as an admin, block it for
/// maintenance, or be told who has it and offered a message.
///
/// A mixin rather than a widget, because none of it RENDERS: every
/// branch opens a sheet or calls a repository and reports what happened.
/// The hub keeps the screen; this keeps the decisions.
///
/// The host supplies the handful of things these decisions need — the
/// live/browsing distinction above all, which changes what a tap MEANS
/// rather than just what it books.
/// The decisions live in `seat_tap/`, one concern per file: the tap's dispatch,
/// the seat's day, my own seat, someone else's booking, a blocked seat, the
/// booking sheet and what it sends; the rules they follow in
/// `domain/seat_tap_rules.dart`. This mixin is the door the hub knows.
mixin ReserveSeatActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// LIVE = today with no hand-picked window. A free-seat tap is then a
  /// walk-up ("I am sitting here"), and seats are judged at the INSTANT
  /// rather than across a window — a desk booked for 16:00 must not read
  /// as taken all afternoon.
  bool get isLive;

  /// #772 — the browsed window contains now (workspace wall time).
  bool get windowIsNow;

  BookingGranularity get granularity;

  /// The window a booking would take when not walking up.
  HalfDayWindow get bookingWindow;

  /// Whether the workspace is open at [at] (#186): a closed day refuses
  /// server-side, so the tap must not open a sheet at all.
  bool isWorkspaceOpenAt(DateTime at);

  /// #1301 S4 — whether the opening days and closures have loaded. Until
  /// they have, a day is neither open nor closed: the tap says so and
  /// opens nothing.
  bool get availabilityKnown;

  /// Default end for a start, clamped to the day's last slot.
  DateTime defaultEndFor(DateTime from);

  /// The day's last selectable slot.
  DateTime lastSlotOf(DateTime day);

  /// Opens a reservation's detail sheet.
  Future<void> openReservation(Reservation reservation);

  /// What every action on a seat shares, read as the action starts.
  SeatActionScope get _scope => SeatActionScope(
    context: context,
    ref: ref,
    granularity: granularity,
    isLive: isLive,
    windowIsNow: windowIsNow,
  );

  /// THE tap ([tapSeat]).
  Future<void> onSeatTap(
    FloorPlan plan,
    Seat seat,
    List<Reservation> reservations,
    HalfDayWindow window,
  ) => tapSeat(
    _scope,
    plan,
    (plan: plan, seat: seat, reservations: reservations, window: window),
    day: (availabilityKnown: availabilityKnown, isOpenAt: isWorkspaceOpenAt),
    openSheet: (at, {offerWalkUp = false}) => bookingSheet(
      at.seat,
      at.reservations,
      at.window,
      plan: at.plan,
      offerWalkUp: offerWalkUp,
    ),
  );

  /// The booking sheet ([openSeatBookingSheet]), also reached from the Day and
  /// Week views where a free slot is tapped directly. [walkUp] is whether the
  /// sheet STARTS as "I am sitting here now"; [offerWalkUp] lets the member
  /// choose it there (#2016).
  Future<void> bookingSheet(
    Seat seat,
    List<Reservation> reservations,
    HalfDayWindow window, {
    FloorPlan? plan,
    bool walkUp = false,
    bool offerWalkUp = false,
  }) => openSeatBookingSheet(
    _scope,
    (plan: plan, seat: seat, reservations: reservations, window: window),
    walkUp: walkUp,
    offerWalkUp: offerWalkUp,
  );
}
