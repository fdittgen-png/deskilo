// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 1b -- a class in a room placed on the floor plan holds its place and everything under it, in the window
// it occupies: on an office, the office, its desks and their seats; on a desk, the desk and its seats; on a seat, that
// seat; on the plan's level, the whole plan. Outside its span it holds nothing. A held seat that was free reads
// blocked; one already booked keeps its own state.
import 'package:deskilo/core/theme/seat_state_colors.dart';
import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/presentation/seat_occupancy.dart';
import 'package:deskilo/features/reservations/domain/place_class_span.dart';
import 'package:flutter_test/flutter_test.dart';

Office _office(String id) => Office(
  id: id,
  workspaceId: 'w',
  levelId: 'l',
  name: id,
  color: 0,
  bookableAsWhole: true,
  rect: const GridRect(x: 2, y: 2, w: 20, h: 16),
);

Desk _desk(String id, String office) => Desk(
  id: id,
  workspaceId: 'w',
  officeId: office,
  name: id,
  rect: const GridRect(x: 4, y: 4, w: 12, h: 4),
);

Seat _seat(String id, String desk) => Seat(
  id: id,
  workspaceId: 'w',
  deskId: desk,
  name: id,
  x: 4,
  y: 4,
  orientation: SeatOrientation.n,
  chair: '',
  amenities: const [],
);

final _plan = FloorPlan(
  levelId: 'l',
  offices: [_office('o1'), _office('o2')],
  desks: [_desk('d1', 'o1'), _desk('d2', 'o2')],
  seats: [_seat('s1', 'd1'), _seat('s2', 'd1'), _seat('s3', 'd2')],
);

final _from = DateTime.utc(2030, 3, 5, 9);
final _to = DateTime.utc(2030, 3, 5, 10);

PlaceClassSpan _class(
  String kind,
  String id, {
  int startHour = 9,
  int endHour = 10,
}) => PlaceClassSpan(
  placeKind: kind,
  placeId: id,
  startsAt: DateTime.utc(2030, 3, 5, startHour),
  endsAt: DateTime.utc(2030, 3, 5, endHour),
  title: 'Yoga',
);

({Map<String, ({SeatState state, String label})> spaces, Set<String> seats})
_holds(PlaceClassSpan span) => classHoldsFor(
  plan: _plan,
  spans: [span],
  from: _from,
  to: _to,
  label: (name) => 'Class: $name',
);

void main() {
  test('a class on an office holds the office, its desks and their seats, under its name', () {
    final held = _holds(_class('office', 'o1'));
    expect(held.spaces.keys.toSet(), {'o1', 'd1'});
    expect(held.spaces['o1'], (state: SeatState.blocked, label: 'Class: Yoga'));
    expect(held.seats, {'s1', 's2'});
  });

  test('on a desk, the desk and its seats; on a seat, that seat', () {
    final desk = _holds(_class('desk', 'd2'));
    expect(desk.spaces.keys.toSet(), {'d2'});
    expect(desk.seats, {'s3'});
    final seat = _holds(_class('seat', 's2'));
    expect(seat.spaces, isEmpty);
    expect(seat.seats, {'s2'});
  });

  test('on the plan\'s level, the whole plan; on another level, nothing', () {
    final level = _holds(_class('level', 'l'));
    expect(level.spaces.keys.toSet(), {'o1', 'o2', 'd1', 'd2'});
    expect(level.seats, {'s1', 's2', 's3'});
    expect(_holds(_class('level', 'other')).seats, isEmpty);
  });

  test('outside the class\'s span it holds nothing', () {
    expect(
      _holds(_class('office', 'o1', startHour: 11, endHour: 12)).seats,
      isEmpty,
    );
  });

  test(
    'a held free seat reads blocked; one already booked keeps its state',
    () {
      final states = withClassSeats(
        {'s1', 's2'},
        {'s1': SeatState.free, 's2': SeatState.mine, 's3': SeatState.free},
      );
      expect(states, {
        's1': SeatState.blocked,
        's2': SeatState.mine,
        's3': SeatState.free,
      });
    },
  );
}
