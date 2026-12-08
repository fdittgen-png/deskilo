// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the Demo's rentals, one store per space, built when first read and kept for the session. In Pézenas
// one place of each kind has its rate card and is rented to the billing customer Atelier Lumi, booked in the space's
// reservations for the customer, so the plan and the calendars read it as taken (seed/demo_rental_seed.dart).
import 'package:timezone/timezone.dart' as tz;

import 'data/space_rental_repository.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';
import 'seed/demo_rental_seed.dart';

final _made = Expando<Map<DemoSpaceKey, FakeSpaceRentalRepository>>('demo rentals');

/// The rentals of [key]'s space in [fixture]'s session.
FakeSpaceRentalRepository demoSpaceRentals(DemoFixture fixture, DemoSpaceKey key) =>
    (_made[fixture] ??= {}).putIfAbsent(key, () {
      final bookings = fixture.spaceReservations.at(key);
      final rentals = FakeSpaceRentalRepository(
        book: ({required workspaceId, required customerId, required place, required startsAt, required endsAt}) =>
            bookings.rentPlace(workspaceId, customerId, place, startsAt, endsAt),
        parentOf: demoRentalParentOf,
        location: tz.timeZoneDatabase.locations[demoRentalTimezone],
      );
      if (key == DemoSpaceKey.home) seedDemoRentals(rentals, key.id, fixture.seededAt);
      return rentals;
    });
