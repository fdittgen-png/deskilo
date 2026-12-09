// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1374 / #4718 -- the plan a visitor lands on and the three bookings the Reserve screens show.
import '../../time/calendar_days.dart';
import '../data/floor_plan_repository.dart';
import '../data/reservation_repository.dart';
import '../demo_clock.dart';
import 'demo_dataset_domain.dart';

/// Seeds bookings around [now]: one finished yesterday, one happening
/// today, one next week — the three states the Reserve screens show.
/// #1378 — a demonstration plan a visitor can book on.
///
/// `seedSmallPlan` gives one seat, and the dataset books it, so the first
/// journey the issue asks for — choose a seat and reserve it — had no
/// free seat to choose. The demo desk therefore seats four: enough that
/// the plan reads as a room in use, and enough that there is somewhere
/// to sit.
void seedDemoPlan(FakeFloorPlanRepository plan) {
  plan.seedSmallPlan();
  final first = plan.seats.single;
  // #2327 — one footprint apart, on a desk long enough for four: at three
  // cells apart the 6-cell seats overlapped and A1–A4 read on top of each
  // other on a phone.
  final desk = plan.desks.single;
  plan.desks[0] = desk.copyWith(
    rect: GridRect(
      x: desk.rect.x,
      y: desk.rect.y,
      w: 4 * SeatFootprint.length,
      h: desk.rect.h,
    ),
  );
  for (var i = 1; i < 4; i++) {
    plan.seats.add(
      Seat(
        id: 'demo-seat-$i',
        workspaceId: first.workspaceId,
        deskId: first.deskId,
        name: 'A${i + 1}',
        x: first.x + i * SeatFootprint.length,
        y: first.y,
        orientation: first.orientation,
        chair: first.chair,
        amenities: first.amenities,
      ),
    );
  }
}

void seedDemoReservations(
  FakeReservationRepository reservations,
  FakeFloorPlanRepository plan,
  DateTime now,
) {
  // The LAST seat, so the first one stays free: a visitor must be able to
  // book something on the plan they land on (#1378).
  final seatId = plan.seats.isEmpty ? 'seat-1' : plan.seats.last.id;
  // #2327 — nine o'clock in the space, on any device.
  final today = demoDateOf(now);
  final morning = demoAt(today.year, today.month, today.day, 9);
  reservations.reservations
    ..clear()
    ..addAll([
      Reservation(
        id: 'demo-past',
        workspaceId: 'ws-1',
        seatId: seatId,
        memberId: 'member-2',
        startsAt: addCalendarDays(morning, -1),
        endsAt: addCalendarDays(morning, -1).add(const Duration(hours: 8)),
        status: ReservationStatus.completed,
      ),
      Reservation(
        id: 'demo-today',
        workspaceId: 'ws-1',
        seatId: seatId,
        memberId: 'member-3',
        startsAt: morning,
        endsAt: morning.add(const Duration(hours: 8)),
        status: ReservationStatus.checkedIn,
      ),
      Reservation(
        id: 'demo-next-week',
        workspaceId: 'ws-1',
        seatId: seatId,
        memberId: 'member-1',
        startsAt: addCalendarDays(morning, 7),
        endsAt: morning.add(const Duration(days: 7, hours: 8)),
        status: ReservationStatus.reserved,
      ),
    ]);
}
