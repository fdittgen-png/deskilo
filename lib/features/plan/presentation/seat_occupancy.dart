// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared seat-occupancy derivations of the read-only plan canvases: which
// reservation holds a seat over the browsed window, the occupant's label,
// the per-seat paint states and the online (presence-dot) seats. Formerly
// duplicated between plan_screen and reserve_screen ("same rule as the
// Plan tab").
import '../../../core/places/place_class_span.dart';
import '../../../core/presence/presence_rules.dart';
import '../../profile/domain/profile.dart';
import '../../reservations/domain/reservation.dart';
import '../../reservations/domain/seat_state_logic.dart';
import '../../workspace/domain/member.dart';
import '../domain/floor_plan.dart';
import '../domain/seat.dart';

/// First word of a member's display name — the seat-label shorthand.
String _firstNameOf(String name) => name.split(' ').firstOrNull ?? name;

/// The reservation holding [seat] over the browsed window: at the instant
/// [from] when [to] is null (walk-up "now" browsing), else anywhere within
/// `[from, to)`. [now] frees a seat that was left early in the running window.
Reservation? occupantOnSeat({
  required FloorPlan plan,
  required Seat seat,
  required List<Reservation> reservations,
  required DateTime from,
  DateTime? to,
  DateTime? now,
}) =>
    to == null
        ? reservationOnSeatAt(
            plan: plan,
            seat: seat,
            reservations: reservations,
            at: from,
          )
        : reservationOnSeatInRange(
            plan: plan,
            seat: seat,
            reservations: reservations,
            from: from,
            to: to,
            now: now,
          );

/// The seats [memberId] has checked in on within the window: their own seat reads the same booked and taken otherwise.
Set<String> presentSeatIdsFor({
  required FloorPlan plan,
  required List<Reservation> reservations,
  required String? memberId,
  required DateTime from,
  required DateTime now,
  DateTime? to,
}) => {
  for (final seat in plan.seats)
    if (occupantOnSeat(plan: plan, seat: seat, reservations: reservations, from: from, to: to, now: now) case final r?
        when r.memberId == memberId && r.status == ReservationStatus.checkedIn)
      seat.id,
};

/// Painter label of [seat]: the occupant's first name, '' when free.
String occupantLabelFor({
  required FloorPlan plan,
  required Seat seat,
  required List<Reservation> reservations,
  required Map<String, String> names,
  required DateTime from,
  DateTime? to,
  DateTime? now,
}) {
  final r = occupantOnSeat(
    plan: plan,
    seat: seat,
    reservations: reservations,
    from: from,
    to: to,
    now: now,
  );
  if (r == null) return '';
  return _firstNameOf(names[r.memberId] ?? '');
}

/// Whole-space paint overlays (#462): office/desk id → the reserved
/// state and the occupant's first name, for every whole-office,
/// whole-desk and whole-level reservation covering the browsed window.
/// The seats already tint (#452); this makes the ROOM itself say
/// "reserved — by whom" to every user. A whole-level booking covers
/// every office and desk of the plan.
Map<String, ({SeatState state, String label})> spaceOverlaysFor({
  required FloorPlan plan,
  required List<Reservation> reservations,
  required Map<String, String> names,
  required String? myMemberId,
  required DateTime from,
  DateTime? to,
}) {
  final overlays = <String, ({SeatState state, String label})>{};
  bool covers(Reservation r) =>
      to == null ? r.coversInstant(from) : r.coversRange(from, to);
  ({SeatState state, String label}) entryOf(Reservation r) => (
        state: r.memberId == myMemberId
            ? SeatState.mine
            : r.status == ReservationStatus.checkedIn
                ? SeatState.occupied
                : SeatState.reserved,
        label: _firstNameOf(names[r.memberId] ?? ''),
      );
  final officeIds = {for (final o in plan.offices) o.id};
  final deskIds = {for (final d in plan.desks) d.id};
  for (final r in reservations) {
    if (!covers(r)) continue;
    final officeId = r.officeId;
    final deskId = r.deskId;
    if (officeId != null && officeIds.contains(officeId)) {
      overlays.putIfAbsent(officeId, () => entryOf(r));
    } else if (deskId != null && deskIds.contains(deskId)) {
      overlays.putIfAbsent(deskId, () => entryOf(r));
    } else if (r.levelId != null && r.levelId == plan.levelId) {
      for (final id in officeIds) {
        overlays.putIfAbsent(id, () => entryOf(r));
      }
      for (final id in deskIds) {
        overlays.putIfAbsent(id, () => entryOf(r));
      }
    }
  }
  return overlays;
}

/// Per-seat paint states over the browsed window. On a closed day (#186)
/// every seat renders in the muted blocked state — nothing looks bookable.
Map<String, SeatState> seatStatesFor({
  required FloorPlan plan,
  required List<Reservation> reservations,
  required String? myMemberId,
  required DateTime from,
  DateTime? to,
  DateTime? now,
  bool dayOpen = true,
}) =>
    {
      for (final seat in plan.seats)
        seat.id: !dayOpen
            ? SeatState.blocked
            : to == null
                ? seatStateAt(
                    plan: plan,
                    seat: seat,
                    reservations: reservations,
                    myMemberId: myMemberId,
                    at: from,
                  )
                : seatStateInRange(
                    plan: plan,
                    seat: seat,
                    reservations: reservations,
                    myMemberId: myMemberId,
                    from: from,
                    to: to,
                    now: now,
                  ),
    };

/// Per-seat DAY PHASES (#575): what the browsed day already held or
/// still holds for each seat — the ring the painter draws so a glance
/// answers "did/does/will anything happen on this seat today". Closed
/// days carry no phases: every seat is blocked anyway.
Map<String, SeatDayPhase> seatDayPhasesFor({
  required FloorPlan plan,
  required List<Reservation> reservations,
  required DateTime at,
  bool dayOpen = true,
}) =>
    {
      if (dayOpen)
        for (final seat in plan.seats)
          seat.id: seatDayPhaseAt(
            plan: plan,
            seat: seat,
            reservations: reservations,
            at: at,
          ),
    };

/// Seats whose occupant is online (presence heartbeat): the painter marks
/// them with a green dot. Resolves each taken seat's occupant → member →
/// profile last-seen, same rule as the directory.
///
/// #2486 -- [onlineWindow] is the workspace's presence setting
/// (`presence.online_window_minutes`), the registry default when omitted;
/// [window] is the booking window the dots are drawn for and the clock.
Set<String> onlineSeatIdsFor({
  required FloorPlan plan,
  required List<Reservation> reservations,
  required List<Member> members,
  required Map<String, Profile> profiles,
  required ({DateTime from, DateTime? to, DateTime now}) window,
  Duration onlineWindow = PresenceRules.onlineWindow,
}) {
  if (profiles.isEmpty || members.isEmpty) return const {};
  final userIdOf = {for (final m in members) m.id: m.userId};
  bool online(String memberId) {
    final uid = userIdOf[memberId];
    final profile = uid == null ? null : profiles[uid];
    // The directory's rule for a member who is not the reader (#223).
    return resolvePresence(
          lastSeenAt: profile?.lastSeenAt,
          now: window.now,
          onlineWindow: onlineWindow,
        ) ==
        PresenceStatus.online;
  }

  return {
    for (final seat in plan.seats)
      if (occupantOnSeat(
            plan: plan,
            seat: seat,
            reservations: reservations,
            from: window.from,
            to: window.to,
          )
          case final r?)
        if (online(r.memberId)) seat.id,
  };
}

/// #903 — the day, seat by seat: every taken stretch of the browsed day
/// with its place in the opening window. Feeds the divided seat fill on
/// the plan and the "who is here today" timeline behind a tap. A closed
/// day holds nothing: every seat is blocked anyway.
Map<String, List<SeatDaySegment>> seatDaySegmentsFor({
  required FloorPlan plan,
  required List<Reservation> reservations,
  required String? myMemberId,
  required DateTime dayStart,
  required DateTime dayEnd,
  bool dayOpen = true,
}) =>
    {
      if (dayOpen)
        for (final seat in plan.seats)
          seat.id: seatDaySegments(
            plan: plan,
            seat: seat,
            reservations: reservations,
            myMemberId: myMemberId,
            dayStart: dayStart,
            dayEnd: dayEnd,
          ),
    };

/// #4690 1b -- what the classes on placed rooms hold in [from, to): the offices and desks they cover, labelled with
/// [label] of the class's name, and the seats they cover. A class holds its room's place and everything under it; a
/// class on the plan's level holds the whole plan.
({Map<String, ({SeatState state, String label})> spaces, Set<String> seats}) classHoldsFor({
  required FloorPlan plan,
  required List<PlaceClassSpan> spans,
  required DateTime from,
  required DateTime to,
  required String Function(String name) label,
}) {
  final spaces = <String, ({SeatState state, String label})>{};
  final seats = <String>{};
  for (final span in spans) {
    if (!span.overlaps(from, to)) continue;
    final held = (state: SeatState.blocked, label: label(span.title));
    final offices = switch (span.placeKind) {
      PlaceKind.level when span.placeId == plan.levelId => {for (final o in plan.offices) o.id},
      PlaceKind.office => {span.placeId},
      _ => <String>{},
    };
    final desks = {
      for (final d in plan.desks)
        if (offices.contains(d.officeId) || (span.placeKind == PlaceKind.desk && d.id == span.placeId)) d.id,
    };
    for (final id in [...offices, ...desks]) {
      spaces.putIfAbsent(id, () => held);
    }
    seats.addAll([
      for (final seat in plan.seats)
        if (desks.contains(seat.deskId) || (span.placeKind == PlaceKind.seat && seat.id == span.placeId)) seat.id,
    ]);
  }
  return (spaces: spaces, seats: seats);
}

/// #4690 1b -- [states] with every free seat in [held] shown blocked: a class holds it.
Map<String, SeatState> withClassSeats(Set<String> held, Map<String, SeatState> states) => {
  for (final e in states.entries) e.key: held.contains(e.key) && e.value == SeatState.free ? SeatState.blocked : e.value,
};
