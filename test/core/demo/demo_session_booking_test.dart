// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 -- the Demo holds each state of a booking: booked, waiting, given a place from the list, cancelled in time and
// cancelled late; a full class takes the next person on its list, and a freed place goes to the first person waiting.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  final now = DateTime(2026, 12, 4, 10);

  test('a person finds each state once', () async {
    final demo = DemoSessionBooking(() => now);
    final mine = await demo.bookingsOf('ws-1', 'm-1');
    expect(mine.where((b) => b.state == SessionBookingState.booked), hasLength(2), reason: 'booked, and given from the list');
    expect(mine.where((b) => b.state == SessionBookingState.waiting).single.waitingPosition, 1);
    final cancelled = mine.where((b) => b.state == SessionBookingState.cancelled);
    expect(cancelled.where((b) => b.cancelledLate), hasLength(1));
    expect(cancelled.where((b) => !b.cancelledLate), hasLength(1));
    expect(await demo.bookingsOf('ws-1', 'm-1'), hasLength(mine.length), reason: 'seeded once');
  });

  test('the next two weeks of classes; a full one takes the next person on its list', () async {
    final demo = DemoSessionBooking(() => now);
    final all = await demo.upcoming('ws-1', from: now, to: now.add(const Duration(days: 14)));
    expect(all, isNotEmpty);
    expect(all.map((s) => s.startsAt), orderedEquals([...all.map((s) => s.startsAt)]..sort()));
    final pilates = all.firstWhere((s) => s.id == 'demo-session-pilates-6');
    expect(pilates.placesLeft, 0);
    final answer = await demo.book('ws-1', requestId: 'r1', sessionId: pilates.id, memberId: 'm-2');
    expect(answer.state, SessionBookingState.waiting);
    expect(answer.waitingPosition, pilates.waiting + 1);
  });

  test('cancelling after the deadline is late; before it, in time', () async {
    final demo = DemoSessionBooking(() => now);
    final soon = await demo.book('ws-1', requestId: 'r1', sessionId: 'demo-session-yoga-1', memberId: 'm-3');
    // yoga-1 starts tomorrow at 9:00; the deadline is 12 hours before, so at 10:00 today it is still in time
    expect((await demo.cancel('ws-1', requestId: 'r2', bookingId: soon.bookingId)).late, isFalse);
    // #4816 -- 22:00 on the business's clock, where its classes are (never the device's)
    final later = DemoSessionBooking(() => demoAt(2026, 12, 4, 22));
    final b = await later.book('ws-1', requestId: 'r1', sessionId: 'demo-session-yoga-1', memberId: 'm-3');
    expect((await later.cancel('ws-1', requestId: 'r2', bookingId: b.bookingId)).late, isTrue);
  });

  test('a class that has begun is no longer cancelled by the person, and nothing of the booking changes', () async {
    var clock = demoAt(2026, 12, 4, 22);
    final demo = DemoSessionBooking(() => clock);
    final b = await demo.book('ws-1', requestId: 'r1', sessionId: 'demo-session-yoga-1', memberId: 'm-3');
    // yoga-1 starts at 9:00 the next day
    clock = demoAt(2026, 12, 5, 9);
    await expectLater(
      demo.cancel('ws-1', requestId: 'r2', bookingId: b.bookingId),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dko09)),
    );
    final mine = await demo.bookingsOf('ws-1', 'm-3');
    expect(mine.where((m) => m.id == b.bookingId).single.state, SessionBookingState.booked);
  });

  test('a class nobody booked follows its service\'s price; a booked one, a course and an appointment keep theirs', () async {
    var price = 2000;
    final demo = DemoSessionBooking(() => now, priceOf: (id) => id == 'yin' ? price : 0);
    BookableSession yin(String id, {String? course, bool appointment = false}) => BookableSession(id: id,
        serviceName: 'Yin yoga', serviceId: 'yin', startsAt: now.add(const Duration(days: 2)),
        endsAt: now.add(const Duration(days: 2, hours: 1)), capacity: 12, courseSeriesId: course,
        appointment: appointment);
    for (final s in [yin('open'), yin('booked'), yin('course', course: 'c-1'), yin('massage', appointment: true)]) {
      demo.put(s);
    }
    Future<Map<String, bool>> priced() async => {
      for (final s in await demo.upcoming('ws-1', from: now, to: now.add(const Duration(days: 3))))
        if (s.serviceId == 'yin') s.id: s.priced,
    };
    expect(await priced(), {'open': true, 'booked': true, 'course': false, 'massage': false});
    await demo.book('ws-1', requestId: 'r1', sessionId: 'booked', memberId: 'm-3');
    price = 0;
    expect(await priced(), {'open': false, 'booked': true, 'course': false, 'massage': false});
  });
}
