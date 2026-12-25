// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plans the app ships, read as the plan a level draws.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/domain/stored_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// The levels of a template file as the server stores them.
List<Object?> _levels(String key) {
  final file = jsonDecode(File('supabase/templates/$key.json').readAsStringSync()) as Map<String, dynamic>;
  return (file['floor_plan'] as List).cast<Object?>();
}

/// One seat at ([x], 0).
Map<String, Object?> _seat(int x) => {'name': 'S', 'x': x, 'y': 0, 'orientation': 'e', 'chair': 'standard'};

/// A level of one coloured room with one table and [seats] seats.
Map<String, Object?> _level(String room, int seats) => {
  'offices': [
    {
      'name': room,
      'color': 3,
      'x': 0,
      'y': 0,
      'w': 30,
      'h': 20,
      'desks': [
        {
          'name': 'Desk',
          'x': 1,
          'y': 1,
          'w': 20,
          'h': 8,
          'seats': [for (var i = 0; i < seats; i++) _seat(i * 6)],
        },
      ],
    },
  ],
};

void main() {
  for (final (key, room) in [('tiny', 'Main room'), ('association_fr', 'Salle principale')]) {
    test('$key.json: the first floor in full, its room, tables and seats where they stand', () {
      final plan = storedFloorPlan(_levels(key))!;
      expect(plan.offices.single.name, room, reason: 'both floors have four seats: the first one');
      expect(plan.offices.single.color, 0);
      expect(plan.offices.single.rect, const GridRect(x: 0, y: 0, w: 40, h: 24));
      expect(plan.desks, hasLength(2));
      expect(plan.desks.first.rect, const GridRect(x: 2, y: 2, w: 14, h: 8));
      expect(plan.seats, hasLength(4));
      expect([for (final d in plan.desks) plan.seatsOf(d.id).length], [2, 2]);
      expect((plan.seats.first.x, plan.seats.first.y, plan.seats.first.orientation), (4, 4, SeatOrientation.n));
      expect({for (final s in plan.seats) s.id}, hasLength(4), reason: 'every seat has an identity of its own');
    });
  }

  test('the level with the most seats is the one drawn, in the colour of its room', () {
    final plan = storedFloorPlan([_level('Small', 1), _level('Large', 3), _level('Middle', 2)])!;
    expect(plan.offices.single.name, 'Large');
    expect(plan.offices.single.color, 3);
    expect(plan.seats.first.orientation, SeatOrientation.e);
  });

  test('walls and doors are drawn, a photo is not: its file never travels with a template', () {
    final plan = storedFloorPlan([
      {
        ..._level('Room', 1),
        'images': [
          {'x': 0, 'y': 0, 'w': 12, 'h': 1, 'kind': 'wall', 'quarter_turns': 1},
          {'x': 0, 'y': 0, 'w': 12, 'h': 9, 'kind': null},
        ],
      },
    ])!;
    expect(plan.images.single.kind, PlanDecorKind.wall);
    expect(plan.images.single.quarterTurns, 1);
  });

  for (final (what, change) in const [
    ('left of the grid', {'x': -1}),
    ('above the grid', {'y': -1}),
    ('without width', {'w': 0}),
    ('with a height below zero', {'h': -3}),
    ('that ends one cell too far to the right', {'x': 991, 'w': 10}),
    ('that ends one cell too far down', {'y': 991, 'h': 10}),
    ('as wide as no level is', {'w': 1e300}),
    ('at no finite place', {'x': double.infinity}),
    ('of no finite size', {'h': double.infinity}),
  ]) {
    test('a room, a table and a wall $what are left out, the rest is drawn', () {
      final level = _level('Room', 1);
      final room = (level['offices']! as List).single as Map<String, Object?>;
      final desk = (room['desks']! as List).single as Map<String, Object?>;
      const wall = {'x': 0, 'y': 0, 'w': 12, 'h': 1, 'kind': 'wall'};
      final plan = storedFloorPlan([
        {
          'offices': [
            {...room, ...change},
            {
              ...room,
              'desks': [
                {...desk, ...change},
                desk,
              ],
            },
          ],
          'images': [
            {...wall, ...change},
            wall,
          ],
        },
      ])!;
      expect((plan.offices.length, plan.desks.length, plan.seats.length, plan.images.length), (1, 1, 1, 1));
      expect(plan.offices.single.rect, const GridRect(x: 0, y: 0, w: 30, h: 20));
      expect(plan.desks.single.rect, const GridRect(x: 1, y: 1, w: 20, h: 8));
      expect(plan.images.single.rect, const GridRect(x: 0, y: 0, w: 12, h: 1));
    });
  }

  test('an object that ends at the last cell of a level is drawn', () {
    final plan = storedFloorPlan([
      {
        'offices': [
          {'name': 'Hall', 'x': 0, 'y': 0, 'w': 1000, 'h': 1000},
        ],
      },
    ])!;
    expect(plan.offices.single.rect, const GridRect(x: 0, y: 0, w: 1000, h: 1000));
  });

  test('a seat off the grid or at no finite place is left out', () {
    final level = _level('Room', 1);
    final desk = ((level['offices']! as List).single as Map)['desks'] as List;
    (desk.single as Map)['seats'] = [
      for (final change in const [
        {'x': -1},
        {'y': -1},
        {'x': 1000},
        {'y': 1000},
        {'x': double.infinity},
        {'y': double.infinity},
        {'x': 5},
      ])
        {..._seat(0), ...change},
    ];
    expect(storedFloorPlan([level])!.seats.single.x, 5);
  });

  test('a number written too large to be one (1e400) leaves its object out, whatever it says', () {
    final plan = storedFloorPlan(
      jsonDecode('[{"offices": ['
          '{"name": "Far", "x": 1e400, "y": 0, "w": 9, "h": 9},'
          '{"name": "Colour", "color": 1e400, "x": 0, "y": 0, "w": 9, "h": 9},'
          '{"name": "Room", "x": 0, "y": 0, "w": 9, "h": 9}],'
          '"images": [{"kind": "wall", "x": 0, "y": 0, "w": 9, "h": 1, "quarter_turns": -1e400}]}]') as List,
    )!;
    expect(plan.offices.single.name, 'Room');
    expect(plan.images, isEmpty);
  });

  test('a level draws its first 2,000 objects: rooms, tables, seats and symbols together', () {
    const wall = {'x': 0, 'y': 0, 'w': 12, 'h': 1, 'kind': 'wall'};
    Map<String, Object?> level(int seats) => {..._level('Room', 0), 'images': List.filled(10, wall)}
      ..update('offices', (offices) => [
        {
          ...(offices! as List).single as Map<String, Object?>,
          'desks': [
            {'name': 'Desk', 'x': 1, 'y': 1, 'w': 20, 'h': 8, 'seats': List.filled(seats, _seat(0))},
          ],
        },
      ]);
    (int, int) drawn(int seats) {
      final plan = storedFloorPlan([level(seats)])!;
      return (plan.seats.length, plan.images.length);
    }

    expect(drawn(1988), (1988, 10), reason: 'one room, one table, 1,988 seats and ten walls are 2,000');
    expect(drawn(1995), (1995, 3));
    expect(drawn(3000), (1998, 0));
    final rooms = storedFloorPlan([
      {'offices': List.filled(2500, (_level('Room', 0)['offices']! as List).single)},
    ])!;
    expect((rooms.offices.length, rooms.desks.length), (1000, 1000));
  });

  test('a plan without geometry, an empty one and one of another shape cannot be drawn', () {
    expect(storedFloorPlan(const []), isNull);
    expect(
      storedFloorPlan(const [
        {
          'name': 'Ground',
          'offices': [
            {'name': 'Room', 'desks': <Object?>[]},
          ],
        },
      ]),
      isNull,
    );
    expect(
      storedFloorPlan(const [
        'level',
        7,
        null,
        {'offices': 'none'},
      ]),
      isNull,
    );
  });
}
