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
