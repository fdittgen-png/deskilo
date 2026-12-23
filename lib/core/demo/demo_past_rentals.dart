// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two rentals of the Demo that are over and on no invoice, so that its invoicing page has a customer to invoice on whatever
// day it is opened.
import 'package:timezone/timezone.dart' as tz;

import 'data/demo_rentals_domain.dart';
import 'data/reservations/demo_reservations_domain.dart';
import 'data/space_rental_repository.dart';
import 'demo_fixture.dart';
import 'demo_space_ids.dart';
import 'seed/demo_space_seed.dart';

/// Lays down in [rentals] two mornings [customerId] rented the last studio seat, two and five days before the Demo's today,
/// each two hours at €6. They are written as they stand: a new booking of a day that is over is refused.
void layPastRentals(
  DemoFixture fixture,
  FakeRentalSeriesRepository rentals, {
  required String customerId,
  required tz.Location location,
}) {
  final today = tz.TZDateTime.from(fixture.seededAt, location);
  final place = (kind: RentalPlaceKind.seat, id: DemoSpace.studioSeats.last);
  for (final daysAgo in [5, 2]) {
    final start = tz.TZDateTime(location, today.year, today.month, today.day - daysAgo, 7).toUtc();
    final end = start.add(const Duration(hours: 2));
    final id = 'demo-rental-past-$daysAgo';
    fixture.reservations.reservations.add(
      Reservation(
        id: id,
        workspaceId: demoFirstSpaceId,
        seatId: place.id,
        memberId: customerId,
        startsAt: start,
        endsAt: end,
        status: ReservationStatus.completed,
        rented: true,
      ),
    );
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
}
