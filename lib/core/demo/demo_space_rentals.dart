// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the Demo's rentals, one store per space, built when first read and kept for the session. In Pézenas
// one place of each kind has its rate card and is rented to the billing customer Atelier Lumi, booked in the space's
// reservations for the customer, so the plan and the calendars read it as taken.
import 'package:timezone/timezone.dart' as tz;

import 'data/space_rental_repository.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';
import 'seed/demo_space_seed.dart';

/// The time zone the Demo's home space counts its rental units in.
const _timezone = 'Europe/Paris';

final _made = Expando<Map<DemoSpaceKey, FakeSpaceRentalRepository>>('demo rentals');

/// The rentals of [key]'s space in [fixture]'s session.
FakeSpaceRentalRepository demoSpaceRentals(DemoFixture fixture, DemoSpaceKey key) =>
    (_made[fixture] ??= {}).putIfAbsent(key, () {
      final bookings = fixture.spaceReservations.at(key);
      final rentals = FakeSpaceRentalRepository(
        book: bookings.rentPlace,
        location: tz.timeZoneDatabase.locations[_timezone],
      );
      if (key == DemoSpaceKey.home) {
        rentals.seedOneOfEachKind(
          key.id,
          fixture.seededAt,
          customerId: 'demo-customer-lumi',
          places: (
            level: DemoSpace.firstFloor,
            office: DemoSpace.studio,
            desk: DemoSpace.teamDesk,
            seats: DemoSpace.studioSeats,
          ),
        );
      }
      return rentals;
    });
