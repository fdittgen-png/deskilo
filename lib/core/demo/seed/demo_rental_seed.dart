// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the Demo's rate cards and rentals in Pézenas: one place of each kind rented to the billing customer
// Atelier Lumi, each by its own rate card, and seat S2 taking its table's prices.
//   the First floor (a level)   by the day, 1–4 days €600 each, from 5 days €500 each; one day, the Monday after next
//   the Studio (an office)      by the hour €35, the half day €90, the day €160; next Saturday 9:00–17:00, as picked
//                               (the day is cheaper than eight hours or two halves)
//   the Team desk (a table)     by the day €45, by the week €200; three days, Tuesday to Thursday next week
//   seat S1 (a seat)            by the hour €6; three hours next Monday from 9:00
//   seat S2                     no prices of its own: it takes the Team desk's
import 'dart:async';

import '../../../features/money/domain/space_rental.dart';
import '../data/space_rental_repository.dart';
import 'demo_space_seed.dart';

/// The time zone the Demo's home space counts its rental units in.
const demoRentalTimezone = 'Europe/Paris';

/// The billing customer the Demo rents its places to.
const _lumi = 'demo-customer-lumi';

const _level = (kind: RentalPlaceKind.level, id: DemoSpace.firstFloor);
const _studio = (kind: RentalPlaceKind.office, id: DemoSpace.studio);
const _desk = (kind: RentalPlaceKind.desk, id: DemoSpace.teamDesk);
final _seat1 = (kind: RentalPlaceKind.seat, id: DemoSpace.studioSeats.first);
final _seat2 = (kind: RentalPlaceKind.seat, id: DemoSpace.studioSeats.last);

/// The place a Demo place belongs to: a Studio seat's table, the table's office, an office's level.
RentalPlace? demoRentalParentOf(RentalPlace place) => switch (place.kind) {
  RentalPlaceKind.seat when DemoSpace.studioSeats.contains(place.id) => _desk,
  RentalPlaceKind.desk when place.id == DemoSpace.teamDesk => _studio,
  RentalPlaceKind.office when place.id == DemoSpace.studio || place.id == DemoSpace.meetingRoom => _level,
  _ => null,
};

PriceRuleLine _line(RentalPlace place, PriceUnit unit, int cents, {int from = 1, int? to}) =>
    PriceRuleLine(place: place, unit: unit, fromUnits: from, toUnits: to, priceMinor: cents);

/// Prices the Demo's places and rents one of each kind from [today].
void seedDemoRentals(FakeSpaceRentalRepository rentals, String workspaceId, DateTime today) {
  unawaited(_seed(rentals, workspaceId, today));
}

Future<void> _seed(FakeSpaceRentalRepository rentals, String workspaceId, DateTime today) async {
  await rentals.setLines(workspaceId, _level, [
    _line(_level, PriceUnit.day, 60000, to: 4),
    _line(_level, PriceUnit.day, 50000, from: 5),
  ]);
  await rentals.setLines(workspaceId, _studio, [
    _line(_studio, PriceUnit.hour, 3500),
    _line(_studio, PriceUnit.halfDay, 9000),
    _line(_studio, PriceUnit.day, 16000),
  ]);
  await rentals.setLines(workspaceId, _desk, [
    _line(_desk, PriceUnit.day, 4500),
    _line(_desk, PriceUnit.week, 20000),
  ]);
  await rentals.setLines(workspaceId, _seat1, [_line(_seat1, PriceUnit.hour, 600)]);
  await rentals.setFallback(workspaceId, _seat2, on: true);

  DateTime day(int ahead, [int hour = 0]) => DateTime(today.year, today.month, today.day + ahead, hour);
  final toSaturday = (DateTime.saturday - today.weekday) % 7;
  final toMonday = (DateTime.monday - today.weekday + 6) % 7 + 1;
  Future<void> rent(String request, RentalPlace place, DateTime start, {DateTime? end, PriceUnit? unit, int? n}) =>
      rentals.rent(workspaceId, (
        requestId: request,
        customerId: _lumi,
        place: place,
        startsAt: start,
        endsAt: end,
        unit: unit,
        units: n,
      ));
  await rent('demo-rental-saturday', _studio, day(toSaturday, 9), end: day(toSaturday, 17));
  await rent('demo-rental-seat', _seat1, day(toMonday, 9), unit: PriceUnit.hour, n: 3);
  await rent('demo-rental-desk', _desk, day(toMonday + 1, 9), unit: PriceUnit.day, n: 3);
  await rent('demo-rental-level', _level, day(toMonday + 7, 9), unit: PriceUnit.day, n: 1);
}
