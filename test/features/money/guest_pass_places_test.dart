// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of a guest pass sale: floor by floor and by name as a person counts, read from the rows of the server; and
// the stays a pass needs its place for.
import 'package:deskilo/features/money/data/supabase_guest_pass_repository.dart';
import 'package:deskilo/features/money/domain/guest_pass.dart';
import 'package:flutter_test/flutter_test.dart';

/// A row of the seats as the server answers it, with its table, room and floor.
Map<String, Object?> _row(String id, String name, String floor, int order) => {
  'id': id,
  'name': name,
  'desks': {
    'offices': {
      'levels': {'name': floor, 'sort_order': order},
    },
  },
};

void main() {
  test('the places stand floor by floor in the order of the floors, and by name as a person counts', () {
    final places = guestPassPlacesOf([
      for (final row in [
        _row('s1', 'A1', 'First floor', 1),
        _row('s2', 'A10', 'Ground floor', 0),
        _row('s3', 'A2', 'Ground floor', 0),
        _row('s4', 'B1', 'Basement', 2),
        _row('s5', 'a1', 'Ground floor', 0),
      ])
        guestPassSeatOf(row),
    ]);
    expect(
      [for (final p in places) p.label],
      ['Ground floor · a1', 'Ground floor · A2', 'Ground floor · A10', 'First floor · A1', 'Basement · B1'],
    );
    expect(places.first.seatId, 's5');
  });

  test('a seat whose floor cannot be read is listed by its name alone', () {
    expect(guestPassPlacesOf([guestPassSeatOf({'id': 's1', 'name': 'A1', 'desks': null})]).single, (
      seatId: 's1',
      label: 'A1',
    ));
  });

  GuestPassDraft draft({int start = 540, int end = 1080, int days = 1, String? seat = 's1'}) => GuestPassDraft(
    offer: null,
    seatId: seat,
    day: DateTime(2026, 12, 30),
    startMinutes: start,
    endMinutes: end,
    days: days,
  );

  test('a pass of several days needs its place at the same hours of each day', () {
    expect(guestPassStays(draft(days: 3).time!, DateTime.new), [
      (from: DateTime(2026, 12, 30, 9), to: DateTime(2026, 12, 30, 18)),
      (from: DateTime(2026, 12, 31, 9), to: DateTime(2026, 12, 31, 18)),
      (from: DateTime(2027, 1, 1, 9), to: DateTime(2027, 1, 1, 18)),
    ]);
  });

  test('a draft that ends before it starts, or has no day, asks for no place', () {
    expect(draft(start: 600, end: 600).time, isNull);
    expect(draft(days: 0).time, isNull);
  });

  test('a taken place is a problem of the draft, another one is not', () {
    expect(guestPassProblems(draft(), taken: {'s1'}), contains(GuestPassProblem.seatTaken));
    expect(guestPassProblems(draft(), taken: {'s2'}), isNot(contains(GuestPassProblem.seatTaken)));
    expect(guestPassProblems(draft(seat: null), taken: {'s2'}), isNot(contains(GuestPassProblem.seatTaken)));
  });
}
