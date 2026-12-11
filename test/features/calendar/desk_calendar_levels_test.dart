// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4847 — the desk calendar groups its places by level id: a booked office
// stands with the seats of its level (it used to come after every level and
// open a second group of the same name), a place on no known level is drawn
// last under its own heading, and two levels of one name are told apart the
// same way Reserve's level menu tells them apart.
import 'package:deskilo/app/desk_calendar/desk_calendar.dart';
import 'package:deskilo/app/desk_calendar/desk_grid_rows.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/level_labels.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter_test/flutter_test.dart';

Seat _seat(String id) => Seat(
  id: id,
  workspaceId: 'ws',
  deskId: 'd',
  name: id.toUpperCase(),
  x: 0,
  y: 0,
  orientation: SeatOrientation.n,
  chair: '',
  amenities: const [],
);

FloorPlan _plan(String level, List<String> seats) => FloorPlan(
  levelId: level,
  offices: const [],
  desks: const [],
  seats: [for (final s in seats) _seat(s)],
);

Reservation _office(String id, String office) => Reservation(
  id: id,
  workspaceId: 'ws',
  officeId: office,
  memberId: 'm1',
  startsAt: DateTime.utc(2026, 5, 15, 14),
  endsAt: DateTime.utc(2026, 5, 15, 16),
  status: ReservationStatus.reserved,
);

Level _level(String id, String name, int order) =>
    Level(id: id, workspaceId: 'ws', name: name, sortOrder: order);

/// What the grid's place column says, top to bottom.
List<String> _column(List<DeskGridEntry> entries) => [
  for (final e in entries)
    if (e.header != null) '# ${e.header}' else e.place!.name,
];

void main() {
  final levels = [
    _level('ground', 'Ground floor', 0),
    _level('first', 'First floor', 1),
    _level('annex', 'Annex, 1st floor', 3),
  ];
  final plans = [
    _plan('ground', ['a1']),
    _plan('first', ['s1', 's2']),
    _plan('annex', const []),
  ];

  test('a booked room stands under its own level, once', () {
    final rows = deskPlaceRows(
      plans: plans,
      filter: const DeskFilter(),
      bookings: [_office('studio', 'room-studio'), _office('meeting', 'office-meeting')],
      names: const {'room-studio': 'Studio', 'office-meeting': 'Meeting room'},
      levelOf: const {'room-studio': 'annex', 'office-meeting': 'first'},
    );
    final entries = deskGridEntries(rows, levelLabels(levels), noLevel: 'Without a level');
    expect(_column(entries), [
      '# Ground floor',
      'A1',
      '# First floor',
      'S1',
      'S2',
      'Meeting room',
      '# Annex, 1st floor',
      'Studio',
    ]);
  });

  test('a place on no known level is still drawn, last, under its heading', () {
    final rows = deskPlaceRows(
      plans: plans,
      filter: const DeskFilter(),
      bookings: [_office('lost', 'office-lost'), _office('gone', 'office-gone')],
      names: const {'office-lost': 'Lost room', 'office-gone': 'Gone room'},
      levelOf: const {'office-gone': 'a-level-deleted'},
    );
    final entries = deskGridEntries(rows, levelLabels(levels), noLevel: 'Without a level');
    expect(_column(entries).skip(5), ['# Without a level', 'Lost room', 'Gone room']);
  });

  test('two levels of one name are told apart, the same on every surface', () {
    final twins = [
      _level('first', 'First floor', 1),
      _level('garage-first', 'First floor', 2),
      _level('annex', 'Annex', 3),
    ];
    expect(levelLabels(twins), {
      'first': 'First floor (1)',
      'garage-first': 'First floor (2)',
      'annex': 'Annex',
    });
    final rows = deskPlaceRows(
      plans: [_plan('first', ['s1']), _plan('garage-first', ['g1'])],
      filter: const DeskFilter(),
      bookings: const [],
      names: const {},
      levelOf: const {},
    );
    expect(
      _column(deskGridEntries(rows, levelLabels(twins), noLevel: '')),
      ['# First floor (1)', 'S1', '# First floor (2)', 'G1'],
    );
  });
}
