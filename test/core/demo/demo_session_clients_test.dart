// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4356 and #3635 -- the Demo's clients: a returning client found by name with when the practitioner last had them,
// nobody for one letter; Léa books Camille's massage for Friday at 15:00 from her phone, in the Demo's appointments
// (held for its deposit, as any massage); the same request answers the same appointment; a time taken is refused with
// the next free times and makes no new client; a new client booked is found afterwards.
import 'dart:convert' show jsonDecode;

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_session_clients.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart' show demoAt;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show DemoAppointments;
import 'package:deskilo/features/sessions/data/in_memory_session_clients.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  // Monday 14 December 2026, 09:00 in Paris; Friday is the 18th
  final now = DateTime.utc(2026, 12, 14, 8);
  final friday15 = demoAt(2026, 12, 18, 15);
  late InMemorySessionClients clients;

  setUp(() {
    final fixture = DemoFixture.build();
    final money = DemoMoney(clock: () => now)..services.add(demoStudioMassage);
    money.standaloneInvoiceCommands.business = fixture.space(DemoSpaceKey.home).workspaces;
    clients = InMemorySessionClients(DemoAppointments(money, DemoSessionBooking(() => now)), returning: [
      for (final c in demoReturningClients(now)) SessionClient(memberId: c.id, name: c.name, lastWithMe: c.lastWithMe),
    ]);
  });

  Future<ClientAppointmentAnswer> book(String request, ClientChoice client, {DateTime? at}) => clients.bookForClient(
    'ws-1',
    requestId: request,
    serviceId: demoStudioMassageId,
    practitionerId: 'demo-practitioner-lea',
    startsAt: at ?? friday15,
    client: client,
  );

  test('a returning client is found by name, with when the practitioner last had them; one letter finds nobody', () async {
    final found = await clients.find('ws-1', 'cam');
    expect(found.single.name, 'Camille Roux');
    expect(found.single.lastWithMe, isNotNull);
    expect(await clients.find('ws-1', 'c'), isEmpty);
  });

  test('Léa books Camille for Friday 15:00; the same request answers the same appointment', () async {
    final camille = ExistingClient((await clients.find('ws-1', 'camille')).single);
    final first = await book('r-1', camille);
    expect(first.appointment.startsAt, friday15);
    expect(first.appointment.practitionerId, 'demo-practitioner-lea');
    expect(first.memberId, camille.client.memberId);
    final again = await book('r-1', camille);
    expect(again.appointment.booking.bookingId, first.appointment.booking.bookingId);
  });

  test('a time taken is refused with the next free times, and the new client is not kept', () async {
    final camille = ExistingClient((await clients.find('ws-1', 'camille')).single);
    await book('r-1', camille);
    const anna = NewClient(NewClientName(firstName: 'Anna', lastName: 'Weber'));
    final refused = await book('r-2', anna).then<Object?>((_) => null, onError: (Object e) => e);
    expect(refused, isA<PostgrestException>());
    final details = jsonDecode((refused! as PostgrestException).details! as String) as Map<String, Object?>;
    expect(nextFreeTimesOf(details), isNotEmpty);
    expect(await clients.find('ws-1', 'anna'), isEmpty);
  });

  test('a new client booked is found afterwards, with a name only', () async {
    const anna = NewClient(NewClientName(firstName: 'Anna', lastName: 'Weber'));
    final booked = await book('r-3', anna);
    expect(booked.client, 'Anna Weber');
    final found = (await clients.find('ws-1', 'weber')).single;
    expect(found.memberId, booked.memberId);
    expect(found.lastWithMe, isNull);
  });
}
