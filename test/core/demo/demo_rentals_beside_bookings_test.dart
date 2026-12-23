// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's rentals beside the bookings of the person at the desk: a place is rented out though that person has a booking
// then, as on the server, and a read of money books nothing.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter_test/flutter_test.dart';

const _customer = 'demo-customer-lumi';
final _space = DemoSpaceKey.home.id;

void main() {
  test('a place is rented out while the person who does it has a booking of their own', () async {
    final f = DemoFixture.build();
    final from = DateTime.utc(f.seededAt.year + 1, 6, 2, 8);
    final to = from.add(const Duration(hours: 2));
    f.reservations.reservations.add(Reservation(
      id: 'own',
      workspaceId: _space,
      seatId: 'elsewhere',
      memberId: f.reservations.myMemberId,
      startsAt: from,
      endsAt: to,
      status: ReservationStatus.reserved,
    ));
    final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
    // the Demo's own prices are laid down in the background
    for (var i = 0; i < 20 && rentals.rentals.length < 4; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final rented = await rentals.rent(_space, (
      requestId: 'beside',
      customerId: _customer,
      place: (kind: RentalPlaceKind.office, id: DemoSpace.studio),
      startsAt: from,
      endsAt: to,
      unit: PriceUnit.hour,
      units: null,
    ));
    final booking = f.reservations.reservations.singleWhere((r) => r.id == rented.reservationId);
    expect((booking.memberId, booking.rented), (_customer, true));
  });

  test('reading a ledger books nothing', () async {
    final f = DemoFixture.build();
    final before = f.reservations.reservations.length;
    await f.space(DemoSpaceKey.home).money.accountQueries.fetchLedger(_customer);
    await Future<void>.delayed(Duration.zero);
    expect(f.reservations.reservations, hasLength(before));
  });
}
