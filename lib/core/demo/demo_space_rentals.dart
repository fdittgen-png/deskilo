// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the Demo's rentals, one store per space, built when first read and kept for the session. In Pézenas the
// Studio has its rental prices and is rented on the next Saturday to the billing customer Atelier Lumi, booked in the
// space's reservations for the customer, so the plan and the calendars read it as taken.
import 'data/space_rental_repository.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';
import 'seed/demo_space_seed.dart';

final _made = Expando<Map<DemoSpaceKey, FakeSpaceRentalRepository>>('demo rentals');

/// The rentals of [key]'s space in [fixture]'s session.
FakeSpaceRentalRepository demoSpaceRentals(DemoFixture fixture, DemoSpaceKey key) =>
    (_made[fixture] ??= {}).putIfAbsent(key, () {
      final bookings = fixture.spaceReservations.at(key);
      final rentals = FakeSpaceRentalRepository(
        book: ({required workspaceId, required customerId, officeId, levelId, required startsAt, required endsAt}) =>
            bookings.createFor(
              workspaceId: workspaceId,
              subjectMemberId: customerId,
              officeId: officeId,
              levelId: levelId,
              startsAt: startsAt,
              endsAt: endsAt,
            ),
      );
      if (key == DemoSpaceKey.home) rentals.seedStudio(key.id, DemoSpace.studio, fixture.seededAt);
      return rentals;
    });
