// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 — the plan's rows read as its domain, apart from the repository: a
// seat whose enums the app does not know still draws (#1148), a level without
// its booking columns is not bookable as a whole, and a plan bundle missing a
// section reads as empty rather than failing.
import 'package:deskilo/features/plan/data/plan_rows.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _seatRow({String? orientation, String? parking}) => {
  'id': 's1',
  'workspace_id': 'ws-1',
  'desk_id': 'd1',
  'name': 'A1',
  'x': 2,
  'y': 3,
  'orientation': orientation,
  'chair': 'standard',
  'amenities': ['screen'],
  'blocked_from': '2026-12-08T09:00:00Z',
  'blocked_to': null,
  'parking_kind': parking,
};

void main() {
  test('a seat with an orientation and a parking kind the app does not know '
      'still draws, north and standard', () {
    final seat = seatFromRow(_seatRow(orientation: 'nw', parking: 'valet'));
    expect(seat.orientation, SeatOrientation.n);
    expect(seat.parkingKind, ParkingKind.standard);
    expect(seat.resourceKind, ResourceKind.seat);
    expect(seat.blockedFrom, DateTime.utc(2026, 12, 8, 9));
    expect(seat.blockedTo, isNull);
    expect(seat.amenities, ['screen']);
  });

  test('a seat without a parking kind has none', () {
    expect(seatFromRow(_seatRow(orientation: 'e')).parkingKind, isNull);
  });

  test('a level without its booking columns is not booked as a whole', () {
    final level = levelFromRow({
      'id': 'l1',
      'workspace_id': 'ws-1',
      'name': 'Ground',
      'sort_order': 0,
    });
    expect(level.bookableAsWhole, isFalse);
    expect(level.priceCents, 0);
    expect(level.siteId, isNull);
  });

  test('a plan bundle missing a section reads it as empty', () {
    final plan = planFromRows('l1', {
      'seats': [_seatRow(orientation: 's')],
    });
    expect(plan.levelId, 'l1');
    expect(plan.offices, isEmpty);
    expect(plan.desks, isEmpty);
    expect(plan.images, isEmpty);
    expect(plan.seats.single.orientation, SeatOrientation.s);
  });
}
