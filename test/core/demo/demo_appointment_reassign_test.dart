// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5348 -- the Demo's desk hands an appointment to another practitioner, as 1252 does, in Studio Brighton: Ada is refused
// handing Emil's deep-tissue massage to Dalia, who does not give it, and hands Dalia his private lesson at 10:00, between
// her lessons at 9:00 and 11:00. A practitioner not free then is refused with their next free time, a room of another
// kind is refused, and a refusal changes nothing; the same request answers once more.
import 'dart:convert' show jsonDecode;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoStudioSpaceId;
import 'package:deskilo/core/demo/seed/demo_session_facts.dart' show demoBrightonStartsWith;
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show DemoAppointments;
import 'package:deskilo/features/sessions/domain/session_booking_refusal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/class_book.dart';

void main() {
  // Monday 14 December 2026, 09:00 in Paris: Studio Brighton's appointments stand on Wednesday the 16th
  final now = DateTime.utc(2026, 12, 14, 8);
  late DemoSessionBooking book;
  late DemoAppointments appointments;

  setUp(() async {
    final money = DemoMoney(clock: () => now)..services.addAll(demoBrightonAppointments);
    book = classBook(() => now);
    appointments = DemoAppointments(money, book);
    await appointments.bookBefore(demoStudioSpaceId, demoBrightonStartsWith(now));
  });

  const ws = demoStudioSpaceId;
  const massage = 'demo-appointment-brighton-emil-massage';
  const lesson = 'demo-appointment-brighton-emil-lesson';
  const dalia = 'demo-studio-dalia';
  const emil = 'demo-studio-emil';

  /// The reason a refusal names, and the refusal's whole detail.
  Future<Map<String, Object?>> refusal(Future<Object?> call) async {
    try {
      await call;
    } on PostgrestException catch (e) {
      expect(e.code, DkCode.dko08);
      return jsonDecode(e.details! as String) as Map<String, Object?>;
    }
    fail('the reassignment was not refused');
  }

  test('Studio Brighton starts with Emil\'s massage and lesson, and Dalia\'s two lessons', () {
    expect(book.sessionOf(massage)?.practitionerId, emil);
    expect(book.sessionOf(massage)?.roomName, 'Treatment room');
    expect(book.sessionOf(lesson)?.practitionerId, emil);
    expect(book.sessionOf('demo-appointment-brighton-dalia-lesson-early')?.practitionerId, dalia);
    expect(book.sessionOf('demo-appointment-brighton-dalia-lesson-late')?.practitionerId, dalia);
  });

  test('Ada is refused handing Emil\'s massage to Dalia: she does not give it; nothing changes', () async {
    final refused = await refusal(appointments.reassign(ws, requestId: 'r1', sessionId: massage, practitionerId: dalia));
    expect(refused['reason'], SessionBookingRefusal.notDelivered.wire);
    expect(book.sessionOf(massage)?.practitionerId, emil);
  });

  test('then hands Dalia Emil\'s lesson at 10:00, between her two, in the same studio', () async {
    final done = await appointments.reassign(ws, requestId: 'r2', sessionId: lesson, practitionerId: dalia);
    expect(done.practitionerId, dalia);
    expect(done.roomId, 'demo-studio-room-a');
    expect(book.sessionOf(lesson)?.practitionerId, dalia);
    final again = await appointments.reassign(ws, requestId: 'r2', sessionId: lesson, practitionerId: dalia);
    expect(again.replayed, isTrue);
  });

  test('a practitioner not free then is refused with their next free time; nothing changes', () async {
    // Emil takes a massage at 9:00: Dalia's lesson then cannot go to him
    await appointments.book(ws, requestId: 'r3', serviceId: demoBrightonDeepTissueId, practitionerId: emil,
        startsAt: book.sessionOf('demo-appointment-brighton-dalia-lesson-early')!.startsAt, memberId: 'm-other');
    final busy = await refusal(appointments.reassign(ws, requestId: 'r4',
        sessionId: 'demo-appointment-brighton-dalia-lesson-early', practitionerId: emil));
    expect(busy['reason'], SessionBookingRefusal.practitionerBusy.wire);
    expect(busy['next'], hasLength(1));
    expect(book.sessionOf('demo-appointment-brighton-dalia-lesson-early')?.practitionerId, dalia);
  });

  test('a room of another kind is refused; the appointment keeps its own', () async {
    final refused = await refusal(appointments.reassign(ws, requestId: 'r6', sessionId: lesson, practitionerId: dalia,
        roomId: 'demo-studio-room-treatment'));
    expect(refused['reason'], SessionBookingRefusal.noRoom.wire);
    expect(book.sessionOf(lesson)?.practitionerId, emil);
    expect(book.sessionOf(lesson)?.roomName, 'Studio A');
  });
}
