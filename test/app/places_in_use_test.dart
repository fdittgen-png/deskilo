// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- Places in use now counts, per kind, the places that can be booked
// now and those reserved or checked in now, with the plan's own seat-state
// rule: a whole-desk booking holds its seats, a blocked place is not bookable,
// a booking already over holds nothing.
import 'package:deskilo/app/overview_today/places_in_use_card.dart';
import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 5, 13, 10);

Seat _seat(String id, {String desk = 'desk-1', ResourceKind kind = ResourceKind.seat, DateTime? blockedFrom}) => Seat(
  id: id,
  workspaceId: 'ws-1',
  deskId: desk,
  name: id,
  x: 0,
  y: 0,
  orientation: SeatOrientation.n,
  chair: '',
  amenities: const [],
  resourceKind: kind,
  blockedFrom: blockedFrom,
);

Desk _desk(String id) =>
    Desk(id: id, workspaceId: 'ws-1', officeId: 'office-1', name: '', rect: const GridRect(x: 0, y: 0, w: 6, h: 4));

Reservation _booking(String id, {String? seat, String? desk, int from = 9, int to = 12, ReservationStatus status = ReservationStatus.reserved}) =>
    Reservation(
      id: id,
      workspaceId: 'ws-1',
      seatId: seat,
      deskId: desk,
      memberId: 'member-2',
      startsAt: DateTime.utc(2026, 5, 13, from),
      endsAt: DateTime.utc(2026, 5, 13, to),
      status: status,
    );

void main() {
  final plan = FloorPlan(
    levelId: 'level-1',
    offices: const [],
    desks: [_desk('desk-1'), _desk('desk-2')],
    seats: [
      _seat('a'),
      _seat('b'),
      _seat('c', desk: 'desk-2'),
      _seat('d', desk: 'desk-2'),
      _seat('blocked', blockedFrom: DateTime.utc(2026, 5, 2)),
      _seat('room', kind: ResourceKind.room),
      _seat('p1', kind: ResourceKind.parking),
    ],
  );

  test('counts the bookable places per kind and those in use now', () {
    final counts = placesInUseAt([plan], [
      _booking('on-a', seat: 'a'),
      _booking('checked-in-room', seat: 'room', status: ReservationStatus.checkedIn),
    ], _now);
    expect(counts[ResourceKind.seat], (used: 1, bookable: 4), reason: 'a blocked place is not bookable');
    expect(counts[ResourceKind.room], (used: 1, bookable: 1));
    expect(counts[ResourceKind.parking], (used: 0, bookable: 1));
  });

  test('a whole-desk booking holds every seat of the desk', () {
    final counts = placesInUseAt([plan], [_booking('desk-2', desk: 'desk-2')], _now);
    expect(counts[ResourceKind.seat]?.used, 2);
  });

  test('a booking already over, or not yet begun, holds nothing now', () {
    final counts = placesInUseAt([plan], [
      _booking('over', seat: 'a', from: 7, to: 9, status: ReservationStatus.completed),
      _booking('later', seat: 'b', from: 14, to: 16),
    ], _now);
    expect(counts[ResourceKind.seat]?.used, 0);
  });

  test('a plan with no places counts nothing', () {
    expect(placesInUseAt(const [], const [], _now), isEmpty);
  });
}
