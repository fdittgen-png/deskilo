// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- booking an appointment keeps the booking's recovery: a lost answer keeps the request id, so the same intent
// sent again is answered once (never a second appointment); a refusal ends the intent and carries the next free times.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart' show demoAt, demoDateOf;
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show DemoAppointments;
import 'package:deskilo/core/trace/refusal_text.dart' show refusalCodeOf;
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/application/session_booking_commands.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/class_book.dart';

class _Lost implements Exception {
  const _Lost();
}

/// The Demo's appointments, whose answers can be lost on the way back.
class _Dropping implements AppointmentPort {
  _Dropping(this.inner);

  final AppointmentPort inner;
  int drops = 0;
  final List<String> requestIds = [];

  @override
  Future<AppointmentAnswer> book(String w, {required String requestId, required String serviceId, String? practitionerId,
      required DateTime startsAt, required String memberId}) async {
    requestIds.add(requestId);
    final a = await inner.book(w, requestId: requestId, serviceId: serviceId, practitionerId: practitionerId,
        startsAt: startsAt, memberId: memberId);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return a;
  }

  @override
  Future<List<FreeTime>> freeTimes(String w, {required String serviceId, String? practitionerId, required DateTime day}) =>
      inner.freeTimes(w, serviceId: serviceId, practitionerId: practitionerId, day: day);

  @override
  Future<List<AppointmentService>> services(String w) => inner.services(w);

  @override
  Future<AppointmentAnswer> reschedule(String w, {required String requestId, required String bookingId,
      String? practitionerId, required DateTime startsAt}) async {
    requestIds.add(requestId);
    final a = await inner.reschedule(w, requestId: requestId, bookingId: bookingId, practitionerId: practitionerId,
        startsAt: startsAt);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return a;
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 14, 8);
  late DemoSessionBooking book;
  late _Dropping port;
  late SessionBookingCommands commands;
  var n = 0;

  setUp(() {
    final money = DemoMoney(clock: () => now)
      ..services.add(const ServiceItem(
        id: demoStudioMassageId,
        workspaceId: 'ws-1',
        name: 'Massage',
        priceCents: 6000,
        active: true,
        durationMinutes: 60,
        session: ServiceSessionFacts(offeredAs: ServiceOffer.appointment, roomKind: 'Cabine'),
      ));
    book = classBook(() => now);
    port = _Dropping(DemoAppointments(money, book));
    commands = SessionBookingCommands(book, appointments: () => port, newId: () => 'req-${++n}', isLost: (e) => e is _Lost);
  });

  final ten = demoAt(2026, 12, 15, 10);

  test('a lost answer is sent again with the same request and answered once', () async {
    port.drops = 1;
    final lost = await commands.bookAppointment('ws-1', serviceId: demoStudioMassageId, startsAt: ten, memberId: 'm-1');
    expect(lost, isA<SessionCommandLost>());
    final again = await commands.bookAppointment('ws-1', serviceId: demoStudioMassageId, startsAt: ten, memberId: 'm-1');
    expect((again as SessionCommandDone).answer.replayed, isTrue);
    expect(port.requestIds.toSet(), hasLength(1));
    final sessions = await book.upcoming('ws-1', from: ten, to: ten.add(const Duration(hours: 1)));
    expect(sessions.where((s) => s.capacity == 1), hasLength(1), reason: 'one appointment, never two');
  });

  test('a time taken meanwhile is refused with the next free times, and the next tap is a new request', () async {
    await commands.bookAppointment('ws-1', serviceId: demoStudioMassageId, startsAt: ten, memberId: 'm-1');
    final refused = await commands.bookAppointment('ws-1', serviceId: demoStudioMassageId, startsAt: ten, memberId: 'm-2');
    final error = (refused as SessionCommandRefused).error;
    expect(nextFreeTimesOf(refusalCodeOf(error).details), isNotEmpty);
    await commands.bookAppointment('ws-1', serviceId: demoStudioMassageId, startsAt: ten, memberId: 'm-2');
    expect(port.requestIds.toSet(), hasLength(3));
  });

  test('#3637 an appointment moved: the new time booked, the old one free again; a lost answer resent once', () async {
    final booked = await commands.bookAppointment('ws-1', serviceId: demoStudioMassageId, startsAt: ten, memberId: 'm-1');
    final bookingId = (booked as SessionCommandDone).answer.bookingId;
    final noon = ten.add(const Duration(hours: 2));
    port.drops = 1;
    final lost = await commands.rescheduleAppointment('ws-1', bookingId: bookingId, startsAt: noon);
    expect(lost, isA<SessionCommandLost>());
    final again = await commands.rescheduleAppointment('ws-1', bookingId: bookingId, startsAt: noon);
    expect((again as SessionCommandDone).answer.replayed, isTrue, reason: 'the same request answers once');
    final day = await port.freeTimes('ws-1', serviceId: demoStudioMassageId, day: demoDateOf(ten));
    expect(day.map((t) => t.startsAt), contains(ten), reason: 'the old time is free again');
    expect(day.map((t) => t.startsAt), isNot(contains(noon)), reason: 'the new one is taken');
  });

  test('#3637 a move to a time that is not free is refused with the next free times, the old time kept', () async {
    final first = await commands.bookAppointment('ws-1', serviceId: demoStudioMassageId, startsAt: ten, memberId: 'm-1');
    final noon = ten.add(const Duration(hours: 2));
    await commands.bookAppointment('ws-1', serviceId: demoStudioMassageId, startsAt: noon, memberId: 'm-2');
    final refused = await commands.rescheduleAppointment('ws-1',
        bookingId: (first as SessionCommandDone).answer.bookingId, startsAt: noon);
    expect(nextFreeTimesOf(refusalCodeOf((refused as SessionCommandRefused).error).details), isNotEmpty);
    final day = await port.freeTimes('ws-1', serviceId: demoStudioMassageId, day: demoDateOf(ten));
    expect(day.map((t) => t.startsAt), isNot(contains(ten)), reason: 'the refused move gives the old time back');
  });
}
