// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #687 — the rules a tap on a seat follows, apart from the sheets it opens:
// which state the seat is judged in (at the instant while live, across the
// window while browsing), whether the gate refuses before a sheet opens, and
// who an admin may book for or check in. Pure Dart: the facts in, the answer
// out.
import '../../plan/domain/floor_plan.dart';
import '../../plan/domain/half_day_windows.dart';
import '../../plan/domain/seat.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace_feature.dart';
import 'booking_gate.dart';
import 'reservation.dart';
import 'seat_state_logic.dart';

/// A tap on [seat] of [plan], with the bookings it is judged against and the
/// window the hub shows; [plan] is null where a Day or Week view booked a seat
/// whose plan has not been resolved.
typedef SeatTapAt = ({
  FloorPlan? plan,
  Seat seat,
  List<Reservation> reservations,
  HalfDayWindow window,
});

/// The state a tap reads: LIVE judges the seat at [now] (a desk booked for
/// 16:00 is free for the walk-up standing at it), browsing across the window
/// (free only when free for all of it).
SeatState tappedSeatState(
  FloorPlan plan,
  SeatTapAt at, {
  required bool live,
  required String? myMemberId,
  required DateTime now,
}) => live
    ? seatStateAt(
        plan: plan,
        seat: at.seat,
        reservations: at.reservations,
        myMemberId: myMemberId,
        at: now,
      )
    : seatStateInRange(
        plan: plan,
        seat: at.seat,
        reservations: at.reservations,
        myMemberId: myMemberId,
        from: at.window.start,
        to: at.window.end,
      );

/// #814 — what the gate refuses before the booking sheet opens for [booked],
/// or null when the sheet opens. With the walk-up offered (#2016) the sheet
/// opens when EITHER action is allowed.
BookingRefusal? refusalBeforeSheet(
  BookingGate gate,
  Seat seat,
  HalfDayWindow booked, {
  required bool walkUp,
  required bool offerWalkUp,
}) {
  final refusal = gate.refusalFor(
    start: booked.start,
    end: booked.end,
    walkUp: walkUp,
    seat: seat,
  );
  final walkUpAllowed =
      offerWalkUp &&
      gate.refusalFor(
            start: booked.start,
            end: booked.end,
            walkUp: true,
            seat: seat,
          ) ==
          null;
  return walkUpAllowed ? null : refusal;
}

/// #106/#408 — whether staff may act for other members: the bookForOthers
/// feature on and the person acting for reservations.
bool mayActForOthers(Set<WorkspaceFeature> features, {required bool staff}) =>
    features.contains(WorkspaceFeature.bookForOthers) && staff;

/// #106 — the active members an admin may book for, each with its name;
/// empty when nobody may be booked for (no "Book for" picker at all).
List<({String id, String name})> bookingCandidatesOf(
  Iterable<Member> members,
  Map<String, String> names, {
  required bool mayActForOthers,
}) => !mayActForOthers
    ? const []
    : [
        for (final m in members.where((m) => m.status == MemberStatus.active))
          (id: m.id, name: names[m.id] ?? ''),
      ];
