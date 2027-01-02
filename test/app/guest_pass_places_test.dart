// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which places the app calls taken for a guest pass: those booked, alone or with their room, or closed during any stay of
// the pass; a booking beside the stays, a cancelled one and one that was ended leave the place free.
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/time/business_calendar.dart';
import 'package:deskilo/features/money/domain/guest_pass.dart';
import 'package:deskilo/features/money/providers/guest_pass_taken_seam.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_floor_plan_repository.dart';
import '../helpers/fake_reservation_repository.dart';
import '../helpers/mock_providers.dart';

/// Two days from nine to six.
final GuestPassTime _time = (day: DateTime(2027, 3, 10), startMinutes: 540, endMinutes: 1080, days: 2);

/// [hour] on the [day] of March 2027 on the clock of a space in Tokyo, far from the one of any device here.
DateTime _at(int day, int hour) => DateTime.utc(2027, 3, day, hour - 9);

void main() {
  late FakeFloorPlanRepository plan;
  late FakeReservationRepository bookings;
  late FakeWorkspaceRepository space;
  late String seat;

  setUp(() {
    plan = FakeFloorPlanRepository()..seedSmallPlan();
    // a second seat at the same table
    plan.seats.add(plan.seats.single.copyWith(id: 'seat-b', name: 'A2'));
    bookings = FakeReservationRepository();
    space = FakeWorkspaceRepository.withWorkspace();
    space.workspaces[0] = space.workspaces[0].copyWith(timezone: 'Asia/Tokyo');
    seat = plan.seats.first.id;
  });

  /// Books from [from] to [to], the first seat or the room that [officeId] names.
  void book(DateTime from, DateTime to, {String? officeId, ReservationStatus status = ReservationStatus.reserved}) =>
      bookings.reservations.add(
        Reservation(
          id: 'r${bookings.reservations.length}',
          workspaceId: 'ws-1',
          seatId: officeId == null ? seat : null,
          officeId: officeId,
          memberId: 'member-2',
          startsAt: from,
          endsAt: to,
          status: status,
        ),
      );

  /// The places the sale is told are taken.
  Future<Set<String>> taken() async {
    final container = ProviderContainer(
      // the app's own answer stands among them
      overrides: standardTestOverrides(workspace: space, floorPlan: plan, reservations: bookings),
    );
    addTearDown(container.dispose);
    container.listen(businessCalendarProvider, (_, _) {});
    for (var i = 0; i < 50 && container.read(businessCalendarProvider) == null; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(container.read(businessCalendarProvider)?.timezone, 'Asia/Tokyo');
    container.listen(guestPassTakenSeatsProvider(_time), (_, _) {});
    return container.read(guestPassTakenSeatsProvider(_time).future);
  }

  test('nothing booked: every place is free', () async {
    expect(await taken(), isEmpty);
  });

  test('a booking on the second day takes the place', () async {
    book(_at(11, 17), _at(11, 20));
    expect(await taken(), {seat});
  });

  test('bookings in the evening between the days, or that end as the pass begins, take nothing', () async {
    book(_at(10, 18), _at(11, 9));
    book(_at(10, 8), _at(10, 9));
    expect(await taken(), isEmpty);
  });

  test('a booked room takes every place in it', () async {
    book(_at(10, 9), _at(10, 10), officeId: plan.offices.single.id);
    expect(await taken(), {seat, 'seat-b'});
  });

  test('a cancelled stay and one that was ended take nothing', () async {
    book(_at(10, 9), _at(10, 12), status: ReservationStatus.cancelled);
    book(_at(10, 9), _at(10, 12), status: ReservationStatus.completed);
    expect(await taken(), isEmpty);
  });

  test('a place closed for maintenance is taken', () async {
    plan.seats[1] = plan.seats[1].copyWith(blockedFrom: _at(11, 12));
    expect(await taken(), {'seat-b'});
  });
}
