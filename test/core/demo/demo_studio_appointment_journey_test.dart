// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the Demo's massage, booked as 1176 books an appointment: the free times are Léa's hours on the service's
// step with the quarter hour kept after each massage; booking one makes a session of one in the book of classes; the
// same request answers once; a second person asking for the same time is refused with the next free times.
import 'dart:convert' show jsonDecode;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_appointments.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart' show demoAt;
import 'package:deskilo/core/demo/seed/demo_money_finish.dart' show demoStudioMassageId;
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  // Monday 14 December 2026, 09:00 in Paris; the massages are looked for on the Tuesday
  final now = DateTime.utc(2026, 12, 14, 8);
  final tuesday = DateTime(2026, 12, 15);
  late DemoSessionBooking book;
  late DemoAppointments appointments;

  setUp(() {
    final money = DemoMoney(clock: () => now)
      ..services.add(const ServiceItem(
        id: demoStudioMassageId,
        workspaceId: 'ws-1',
        name: 'Massage',
        priceCents: 6000,
        active: true,
        durationMinutes: 60,
        session: ServiceSessionFacts(
          offeredAs: ServiceOffer.appointment,
          roomKind: 'Cabine',
          delivery: ServiceDelivery.onSite,
          appointment: AppointmentTimes(bufferAfter: 15, step: 30),
        ),
      ));
    book = DemoSessionBooking(() => now);
    appointments = DemoAppointments(money, book);
  });

  DateTime at(int hour, [int minute = 0]) => demoAt(2026, 12, 15, hour, minute);

  test('the massage is offered with Léa, who agreed to be named', () async {
    final services = await appointments.services('ws-1');
    final massage = services.singleWhere((s) => s.id == demoStudioMassageId);
    expect(massage.practitioners.map((p) => p.name), ['Léa Garnier']);
  });

  test('a free time every half hour in her hours, the massage fitting inside them', () async {
    final times = await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: tuesday);
    expect(times.first.startsAt, at(10));
    expect(times.last.startsAt, at(16));
    expect(times, hasLength(13));
  });

  test('a booked time is a session of one; the same request answers once; the next person is offered the next times',
      () async {
    final first = await appointments.book('ws-1',
        requestId: 'r-1', serviceId: demoStudioMassageId, startsAt: at(10), memberId: 'm-1');
    expect(first.booking.state, SessionBookingState.booked);
    final again = await appointments.book('ws-1',
        requestId: 'r-1', serviceId: demoStudioMassageId, startsAt: at(10), memberId: 'm-1');
    expect(again.booking.replayed, isTrue);
    expect(again.sessionId, first.sessionId);
    final sessions = await book.upcoming('ws-1', from: at(0), to: at(23));
    final one = sessions.singleWhere((s) => s.id == first.sessionId);
    expect((one.capacity, one.taken, one.roomName), (1, 1, 'Cabine 2'));

    final left = await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: tuesday);
    expect(left.first.startsAt, at(11, 30), reason: 'the quarter hour after the massage keeps 10:30 and 11:00 from Léa');

    await expectLater(
      appointments.book('ws-1', requestId: 'r-2', serviceId: demoStudioMassageId, startsAt: at(10), memberId: 'm-2'),
      throwsA(isA<PostgrestException>()
          .having((e) => e.code, 'code', DkCode.dko08)
          .having((e) => nextFreeTimesOf(e.details).first.startsAt, 'next', at(11, 30))
          .having((e) => (jsonDecode(e.details! as String) as Map)['reason'], 'reason', 'taken')),
    );
  });
}
