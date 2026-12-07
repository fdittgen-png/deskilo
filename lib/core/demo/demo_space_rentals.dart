// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the Demo's rentals, one store per space, built when first read and kept for the session. In Pézenas the
// Studio has its rental prices and is rented on the next Saturday to the billing customer Atelier Lumi, booked in the
// space's reservations for the customer, so the plan and the calendars read it as taken.
import 'dart:async';

import '../../features/money/domain/space_rental.dart';
import '../../features/reservations/domain/reservation.dart';
import 'data/space_rental_repository.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';
import 'seed/demo_space_seed.dart';

final _made = Expando<Map<DemoSpaceKey, FakeSpaceRentalRepository>>('demo rentals');

/// The rentals of [key]'s space in [fixture]'s session.
FakeSpaceRentalRepository demoSpaceRentals(DemoFixture fixture, DemoSpaceKey key) =>
    (_made[fixture] ??= {}).putIfAbsent(key, () {
      final bookings = fixture.spaceReservations.at(key);
      var next = 0;
      Future<String> book({
        required String workspaceId,
        required String customerId,
        String? officeId,
        String? levelId,
        required DateTime startsAt,
        required DateTime endsAt,
      }) async {
        final id = 'demo-rental-${next++}';
        bookings.reservations.add(
          Reservation(
            id: id,
            workspaceId: workspaceId,
            officeId: officeId,
            levelId: levelId,
            memberId: customerId,
            startsAt: startsAt,
            endsAt: endsAt,
            status: ReservationStatus.reserved,
          ),
        );
        return id;
      }

      final rentals = FakeSpaceRentalRepository(book: book);
      if (key == DemoSpaceKey.home) {
        final ws = key.id;
        rentals.prices.addAll([
            for (final (unit, cents) in const [(RoomFeeUnit.hour, 3500), (RoomFeeUnit.halfDay, 9000), (RoomFeeUnit.day, 16000)])
              (workspaceId: ws, fee: SpaceRentalFee(officeId: DemoSpace.studio, unit: unit, feeCents: cents)),
        ]);
        final today = fixture.seededAt;
        final saturday = DateTime(today.year, today.month, today.day + ((DateTime.saturday - today.weekday) % 7 + 7) % 7);
        unawaited(
          rentals.rent(ws, (
            requestId: 'demo-rental-saturday',
            customerId: 'demo-customer-lumi',
            officeId: DemoSpace.studio,
            levelId: null,
            startsAt: saturday.add(const Duration(hours: 9)),
            endsAt: saturday.add(const Duration(hours: 17)),
          )),
        );
      }
      return rentals;
    });
