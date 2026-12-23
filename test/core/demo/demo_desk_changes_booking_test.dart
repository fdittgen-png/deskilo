// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo changes a booking by the server's rules: its holder and whoever runs the desk give it another place and other
// times, nobody else does; one that waits for a decision keeps both, and a whole space whose bookings need an approval gets
// shorter but not longer.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/booking_right_reservations.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/domain/reservation_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

void main() {
  late RightsCheckedReservationRepository bookings;
  late FakeEventRepository events;
  late DateTime eight;

  /// A booking of [member] from 8 to 12 tomorrow, of a seat or of the whole office.
  Reservation booking(String id, String member, {bool office = false}) => Reservation(
    id: id,
    workspaceId: 'ws-1',
    seatId: office ? null : 'seat-$id',
    officeId: office ? 'office-1' : null,
    memberId: member,
    startsAt: eight,
    endsAt: eight.add(const Duration(hours: 4)),
    status: ReservationStatus.reserved,
  );

  setUp(() {
    bookings = RightsCheckedReservationRepository();
    events = FakeEventRepository();
    wireDecisionEffects(
      events,
      reservations: bookings,
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      money: DemoFixture.build().money,
      now: bookings.now,
    );
    eight = bookings.now().add(const Duration(days: 1));
    bookings.reservations.addAll([
      booking('ana', 'member-2'),
      booking('own', 'member-1'),
      booking('room', 'member-3', office: true),
    ]);
  });

  Reservation of(String id) => bookings.reservations.singleWhere((r) => r.id == id);

  /// Gives [id] the hours [from] to [to] after its present start.
  Future<void> times(String id, int from, int to) => bookings.updateTimes(
    id,
    startsAt: eight.add(Duration(hours: from)),
    endsAt: eight.add(Duration(hours: to)),
  );

  Matcher refusedWith(String code) =>
      throwsA(isA<ReservationRefused>().having((e) => e.refusal.code, 'code', code));

  test('whoever runs the desk moves the booking and gives it new times: the same booking', () async {
    await bookings.movePlace('ana', seatId: 'seat-free');
    await times('ana', 1, 6);
    final changed = of('ana');
    expect((changed.seatId, changed.memberId), ('seat-free', 'member-2'));
    expect(changed.endsAt, eight.add(const Duration(hours: 6)));
  });

  test('a member without that right changes only their own', () async {
    bookings.mayActForOthers = () => false;
    await expectLater(bookings.movePlace('ana', seatId: 'seat-free'), refusedWith(DkCode.dkk29));
    await expectLater(times('ana', 1, 6), refusedWith(DkCode.dkk29));
    await times('own', 1, 3);
    expect(of('own').endsAt, eight.add(const Duration(hours: 3)));
  });

  test('one that waits for a decision keeps its place and times, for its holder too', () async {
    for (final id in ['ana', 'own']) {
      events.events.add(
        WorkspaceEvent(
          id: 'event-$id',
          workspaceId: 'ws-1',
          type: EventType.reservation,
          action: EventAction.created,
          actorMemberId: 'member-1',
          subjectMemberId: 'member-1',
          reservationId: id,
          payload: const {},
          status: EventStatus.pending,
          createdAt: bookings.now(),
        ),
      );
      await expectLater(times(id, 1, 3), refusedWith(DkCode.dkk44));
      await expectLater(bookings.movePlace(id, seatId: 'seat-free'), refusedWith(DkCode.dkk44));
    }
  });

  test('a whole space that needs an approval gets shorter, not longer; a seat is not concerned', () async {
    events.policies.add(ValidationPolicy.defaults('ws-1', EventType.spaceReservation.dbName));
    await expectLater(times('room', 0, 6), refusedWith(DkCode.dkk45));
    await times('room', 1, 3);
    expect(of('room').endsAt, eight.add(const Duration(hours: 3)));
    await times('ana', 0, 6);
    expect(of('ana').endsAt, eight.add(const Duration(hours: 6)));
  });
}
