// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bookings of the Demo's own rentals; the two rentals that are over and on no invoice, so that its invoicing page has
// a customer to invoice on whatever day it is opened; and what its linked customer rents, which that business reads.
import 'package:timezone/timezone.dart' as tz;

import 'data/demo_rentals_domain.dart';
import 'data/reservations/demo_reservations_domain.dart';
import 'data/space_rental_repository.dart';
import 'demo_fixture.dart';
import 'demo_space_ids.dart';
import 'seed/demo_space_seed.dart';

/// Keeps the booking of a rental of the Demo's own space under [id] for the time [held], as it stands: one that is still to
/// come, or [over].
void layRentalBooking(
  DemoFixture fixture,
  String id,
  RentalPlace place, {
  required String customerId,
  required ({DateTime startsAt, DateTime endsAt}) held,
  bool over = false,
}) => fixture.reservations.reservations.add(
  Reservation(
    id: id,
    workspaceId: demoFirstSpaceId,
    levelId: place.kind == RentalPlaceKind.level ? place.id : null,
    officeId: place.kind == RentalPlaceKind.office ? place.id : null,
    deskId: place.kind == RentalPlaceKind.desk ? place.id : null,
    seatId: place.kind == RentalPlaceKind.seat ? place.id : null,
    memberId: customerId,
    startsAt: held.startsAt,
    endsAt: held.endsAt,
    status: over ? ReservationStatus.completed : ReservationStatus.reserved,
    rented: true,
  ),
);

/// Lays down in [rentals] two mornings [customerId] rented the last studio seat, two and five days before the Demo's today,
/// each two hours at €6. They are written as they stand: a new booking of a day that is over is refused.
void layPastRentals(
  DemoFixture fixture,
  FakeRentalSeriesRepository rentals, {
  required String customerId,
  required tz.Location location,
}) {
  for (final daysAgo in [5, 2]) {
    _layMorning(
      fixture,
      rentals,
      'demo-rental-past-$daysAgo',
      customerId: customerId,
      location: location,
      inDays: -daysAgo,
      over: true,
    );
  }
}

/// Lays down what the linked customer [customerId] rents of the last studio seat: a morning three days ago for which
/// nothing was charged, and one in two weeks at €6 an hour.
void layLinkedCustomerRentals(
  DemoFixture fixture,
  FakeRentalSeriesRepository rentals, {
  required String customerId,
  required tz.Location location,
}) {
  _layMorning(
    fixture,
    rentals,
    'demo-rental-linked-free',
    customerId: customerId,
    location: location,
    inDays: -3,
    over: true,
    charged: false,
  );
  _layMorning(
    fixture,
    rentals,
    'demo-rental-linked',
    customerId: customerId,
    location: location,
    inDays: 14,
    over: false,
  );
}

/// Books the last studio seat for [customerId] from 7:00 to 9:00, [inDays] days from the Demo's today, under [id]; with
/// its charge of two hours at €6 when it is [charged].
void _layMorning(
  DemoFixture fixture,
  FakeRentalSeriesRepository rentals,
  String id, {
  required String customerId,
  required tz.Location location,
  required int inDays,
  required bool over,
  bool charged = true,
}) {
  final today = tz.TZDateTime.from(fixture.seededAt, location);
  final place = (kind: RentalPlaceKind.seat, id: DemoSpace.studioSeats.last);
  final start = tz.TZDateTime(location, today.year, today.month, today.day + inDays, 7).toUtc();
  final end = start.add(const Duration(hours: 2));
  layRentalBooking(fixture, id, place, customerId: customerId, held: (startsAt: start, endsAt: end), over: over);
  if (!charged) return;
  rentals.charge(
    demoFirstSpaceId,
    (
      requestId: id,
      customerId: customerId,
      place: place,
      startsAt: start,
      endsAt: null,
      unit: PriceUnit.hour,
      units: 2,
    ),
    id,
    end,
    RentalQuote(
      lineId: 'demo-line-past',
      owner: place,
      unit: PriceUnit.hour,
      mode: PriceLineMode.perUnit,
      units: 2,
      unitPriceMinor: 600,
      amountMinor: 1200,
    ),
  );
}
