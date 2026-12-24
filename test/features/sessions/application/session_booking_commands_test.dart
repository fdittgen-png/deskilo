// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 -- recovery after a lost answer: the same intent is sent again with the same request id, and the server's first
// answer comes back (never a second booking); an answer or a refusal ends the intent. #3635 -- the person's own check-in
// keeps the same recovery, and opens only in the window before the start.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/features/sessions/application/session_booking_commands.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../helpers/class_book.dart';

/// The Demo's book, whose answers can be lost on the way back: the server did the work, the app never heard.
class _Dropping implements SessionBookingPort {
  _Dropping(this.inner);

  final SessionBookingPort inner;
  int drops = 0;
  final List<String> requestIds = [];

  @override
  Future<SessionBookingAnswer> book(String w, {required String requestId, required String sessionId, required String memberId}) async {
    requestIds.add(requestId);
    final answer = await inner.book(w, requestId: requestId, sessionId: sessionId, memberId: memberId);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return answer;
  }

  @override
  Future<SessionBookingAnswer> cancel(String w, {required String requestId, required String bookingId}) async {
    requestIds.add(requestId);
    final answer = await inner.cancel(w, requestId: requestId, bookingId: bookingId);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return answer;
  }

  @override
  Future<SessionBookingAnswer> move(
    String w, {
    required String requestId,
    required String bookingId,
    required String sessionId,
  }) async {
    requestIds.add(requestId);
    final answer = await inner.move(w, requestId: requestId, bookingId: bookingId, sessionId: sessionId);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return answer;
  }

  @override
  Future<SessionBookingAnswer> checkIn(String w, {required String requestId, required String bookingId}) async {
    requestIds.add(requestId);
    final answer = await inner.checkIn(w, requestId: requestId, bookingId: bookingId);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return answer;
  }

  @override
  Future<List<MySessionBooking>> bookingsOf(String w, String m) => inner.bookingsOf(w, m);

  @override
  Future<Map<String, SessionTeacher>> teachers(String w) async => const {};

  @override
  Future<List<BookableSession>> upcoming(String w, {required DateTime from, required DateTime to}) =>
      inner.upcoming(w, from: from, to: to);
}

class _Lost implements Exception {
  const _Lost();
}

void main() {
  var now = DateTime(2026, 12, 4, 10);
  late DemoSessionBooking demo;
  late _Dropping port;
  late SessionBookingCommands commands;
  var n = 0;

  setUp(() {
    now = DateTime(2026, 12, 4, 10);
    demo = classBook(() => now);
    port = _Dropping(demo);
    commands = SessionBookingCommands(port, newId: () => 'req-${++n}', isLost: (e) => e is _Lost);
  });

  test('a lost answer keeps the request: sent again, the first booking is answered, not a second one', () async {
    port.drops = 1;
    final lost = await commands.book('ws-1', sessionId: 'demo-session-yoga-3', memberId: 'm-1');
    expect(lost, isA<SessionCommandLost>());
    expect(commands.awaitsAnswer('book:demo-session-yoga-3:m-1'), isTrue);
    final again = await commands.book('ws-1', sessionId: 'demo-session-yoga-3', memberId: 'm-1');
    final answer = (again as SessionCommandDone).answer;
    expect(answer.replayed, isTrue);
    expect(port.requestIds.toSet(), hasLength(1));
    final yoga = (await demo.bookingsOf('ws-1', 'm-1')).where((b) => b.sessionId == 'demo-session-yoga-3');
    expect(yoga, hasLength(1));
    expect(commands.awaitsAnswer('book:demo-session-yoga-3:m-1'), isFalse);
  });

  test('a refusal ends the intent: the next tap is a new request', () async {
    final first = await commands.book('ws-1', sessionId: 'demo-session-yoga-2', memberId: 'm-1');
    // the Demo seeds a booking of yoga-2 for every person: booking it again is refused
    expect(first, isA<SessionCommandRefused>());
    expect(((first as SessionCommandRefused).error as PostgrestException).code, DkCode.dko08);
    await commands.book('ws-1', sessionId: 'demo-session-yoga-2', memberId: 'm-1');
    expect(port.requestIds.toSet(), hasLength(2));
  });

  test('a lost cancellation is answered once, late or in time as it was', () async {
    final mine = await demo.bookingsOf('ws-1', 'm-1');
    final booked = mine.firstWhere((b) => b.state == SessionBookingState.booked);
    port.drops = 1;
    expect(await commands.cancel('ws-1', bookingId: booked.id), isA<SessionCommandLost>());
    final again = (await commands.cancel('ws-1', bookingId: booked.id)) as SessionCommandDone;
    expect(again.answer.state, SessionBookingState.cancelled);
    expect(again.answer.replayed, isTrue);
  });

  group('#3635 the person checks in to their own class', () {
    Future<(MySessionBooking, BookableSession)> bookedYoga() async {
      final booked = (await demo.bookingsOf('ws-1', 'm-1')).firstWhere((b) => b.sessionId == 'demo-session-yoga-2');
      final session = (await demo.upcoming('ws-1', from: now, to: now.add(const Duration(days: 15))))
          .firstWhere((s) => s.id == booked.sessionId);
      return (booked, session);
    }

    test('before the window opens it is refused as too early, and nothing changes', () async {
      final (booked, _) = await bookedYoga();
      final outcome = await commands.checkIn('ws-1', bookingId: booked.id);
      final error = (outcome as SessionCommandRefused).error as PostgrestException;
      expect(error.code, DkCode.dko14);
      expect(error.details, contains('too_early'));
      final after = (await demo.bookingsOf('ws-1', 'm-1')).firstWhere((b) => b.id == booked.id);
      expect(after.state, SessionBookingState.booked);
    });

    test('inside the window a lost answer is sent again with the same request and the place is attended once', () async {
      final (booked, session) = await bookedYoga();
      now = session.startsAt.subtract(const Duration(minutes: 10));
      port.drops = 1;
      expect(await commands.checkIn('ws-1', bookingId: booked.id), isA<SessionCommandLost>());
      expect(commands.awaitsAnswer('in:${booked.id}'), isTrue);
      final again = (await commands.checkIn('ws-1', bookingId: booked.id)) as SessionCommandDone;
      expect(again.answer.state, SessionBookingState.attended);
      expect(again.answer.replayed, isTrue);
      expect(port.requestIds.toSet(), hasLength(1));
      final after = (await demo.bookingsOf('ws-1', 'm-1')).firstWhere((b) => b.id == booked.id);
      expect(after.state, SessionBookingState.attended);
      // checked in already: a new tap answers the same, it changes nothing
      final repeat = (await commands.checkIn('ws-1', bookingId: booked.id)) as SessionCommandDone;
      expect(repeat.answer.state, SessionBookingState.attended);
      expect(repeat.answer.replayed, isFalse);
    });

    test('once the class is over the check-in is refused as closed', () async {
      final (booked, session) = await bookedYoga();
      now = session.endsAt;
      final outcome = await commands.checkIn('ws-1', bookingId: booked.id);
      expect(((outcome as SessionCommandRefused).error as PostgrestException).details, contains('closed'));
    });
  });
}
