// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's class joined on request, as the server keeps it: Advanced inversions with Dalia on a Saturday, six places.
// The seed holds each state once with the figures the server's rules give (a request lapses a day before the start);
// Bruno asks to join, Ada accepts, and Bruno's Me shows the class booked; and the refusals the server answers.
import 'dart:convert' show jsonDecode;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_join_requests.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  // Monday 14 December 2026, 09:00 in Paris: the class is on Saturday 19 December
  final now = DateTime.utc(2026, 12, 14, 8);
  const ws = 'ws-1';
  const id = DemoSessionBooking.demoInversionsId;
  late DemoSessionBooking book;
  late DemoSessionJoinRequests requests;
  late String me;
  late bool decides;

  setUp(() {
    book = DemoSessionBooking(() => now);
    me = 'member-2';
    decides = false;
    requests = DemoSessionJoinRequests(
      book,
      me: () => me,
      decides: () => decides,
      now: () => now,
      nameOf: (m) => m == 'member-2' ? 'Bruno Kessler' : '',
    );
  });

  Matcher refused(String code, String reason) => throwsA(
    isA<PostgrestException>()
        .having((e) => e.code, 'code', code)
        .having(
          (e) => (jsonDecode(e.details! as String) as Map)['reason'],
          'reason',
          reason,
        ),
  );

  test('Advanced inversions: Dalia, Saturday, six places, joined on request; one place taken by an accepted request', () {
    final s = book.sessionOf(id)!;
    expect(
      (s.serviceName, s.capacity, s.taken, s.join),
      ('Advanced inversions', 6, 1, SessionJoinMode.request),
    );
    expect(
      (s.practitionerId, s.roomName, s.startsAt.weekday),
      ('demo-studio-dalia', 'Studio A', DateTime.saturday),
    );
    expect(
      book
          .sessionOf(DemoSessionBooking.demoInversionsLastWeekId)!
          .startsAt
          .isBefore(now),
      isTrue,
    );
  });

  test('the seed: one accepted, one declined with a reason, one waiting, one lapsed the Saturday before', () {
    final byPerson = {for (final r in requests.all) r.person: r};
    expect(byPerson['Ellie Hughes']!.outcome, JoinRequestOutcome.booked);
    expect(byPerson['Priya Shah']!.state, JoinRequestState.declined);
    expect(byPerson['Priya Shah']!.reason, isNotEmpty);
    final open = byPerson['Tom Ellis']!;
    expect(open.waits, isTrue);
    expect(
      open.lapsesAt,
      book
          .sessionOf(id)!
          .startsAt
          .subtract(
            const Duration(hours: SettingDefaults.sessionsRequestCloseHours),
          ),
    );
    final lapsed = byPerson['Sam Carter']!;
    expect(
      (lapsed.state, lapsed.sessionId),
      (JoinRequestState.lapsed, DemoSessionBooking.demoInversionsLastWeekId),
    );
  });

  test('Bruno asks to join, sees it waiting, Ada accepts it, and his Me shows the class booked', () async {
    final sent = await requests.send(
      ws,
      requestId: 'r-1',
      sessionId: id,
      memberId: me,
      message: 'I hold a headstand.',
    );
    expect(sent.state, JoinRequestState.requested);
    expect(
      (await requests.send(
        ws,
        requestId: 'r-1',
        sessionId: id,
        memberId: me,
      )).replayed,
      isTrue,
    );
    expect((await requests.mine(ws)).single.waits, isTrue);
    expect(
      await requests.waiting(ws),
      isEmpty,
      reason: 'Bruno decides nothing',
    );

    me = 'member-1';
    decides = true;
    final open = await requests.waiting(ws);
    expect(
      open.map((r) => r.person),
      containsAll(['Tom Ellis', 'Bruno Kessler']),
    );
    final bruno = open.singleWhere((r) => r.memberId == 'member-2');
    expect(bruno.mayDecide, isTrue);
    final accepted = await requests.decide(
      ws,
      requestId: 'r-2',
      joinRequestId: bruno.id,
      accept: true,
    );
    expect(accepted.outcome, JoinRequestOutcome.booked);
    expect(book.sessionOf(id)!.taken, 2);
    final mine = book.mineOf(
      'member-2',
      workspaceId: ws,
      workspaceName: 'Atelier du Marché',
    );
    expect(
      mine.where((m) => m.sessionId == id).single.state,
      SessionBookingState.booked,
    );
    await expectLater(
      requests.decide(
        ws,
        requestId: 'r-3',
        joinRequestId: bruno.id,
        accept: false,
      ),
      refused(DkCode.dko08, 'request_decided'),
    );
  });

  test('the refusals the server answers, in its own reasons', () async {
    await expectLater(
      requests.send(
        ws,
        requestId: 'a',
        sessionId: 'demo-session-yoga-2',
        memberId: me,
      ),
      refused(DkCode.dko08, 'request_direct'),
    );
    await expectLater(
      requests.send(
        ws,
        requestId: 'b',
        sessionId: DemoSessionBooking.demoInversionsLastWeekId,
        memberId: me,
      ),
      refused(DkCode.dko08, 'requests_closed'),
    );
    await expectLater(
      requests.send(
        ws,
        requestId: 'c',
        sessionId: id,
        memberId: me,
        message: 'x' * 281,
      ),
      refused(DkCode.dko08, 'message_too_long'),
    );
    await requests.send(ws, requestId: 'd', sessionId: id, memberId: me);
    await expectLater(
      requests.send(ws, requestId: 'e', sessionId: id, memberId: me),
      refused(DkCode.dko08, 'request_waiting'),
    );
    final mine = (await requests.mine(ws)).single;
    await expectLater(
      requests.decide(ws, requestId: 'f', joinRequestId: mine.id, accept: true),
      refused(DkCode.dko08, 'not_allowed'),
    );
    decides = true;
    await expectLater(
      requests.decide(ws, requestId: 'g', joinRequestId: mine.id, accept: true),
      refused(DkCode.dko08, 'own_request'),
    );
    me = 'member-1';
    await expectLater(
      requests.decide(
        ws,
        requestId: 'h',
        joinRequestId: mine.id,
        accept: false,
        reason: 'x' * 501,
      ),
      refused(DkCode.dko08, 'reason_too_long'),
    );
    me = 'member-2';
    expect(
      (await requests.withdraw(
        ws,
        requestId: 'i',
        joinRequestId: mine.id,
      )).state,
      JoinRequestState.withdrawn,
    );
    await expectLater(
      requests.withdraw(ws, requestId: 'j', joinRequestId: mine.id),
      refused(DkCode.dko09, 'request_decided'),
    );
  });

  test(
    'a full class refuses the acceptance and the request keeps waiting',
    () async {
      final s = book.sessionOf(id)!;
      book.put(s.withPlaces(taken: s.capacity, waiting: 0));
      me = 'member-1';
      decides = true;
      final tom = (await requests.waiting(ws)).single;
      await expectLater(
        requests.decide(
          ws,
          requestId: 'r',
          joinRequestId: tom.id,
          accept: true,
        ),
        refused(DkCode.dko08, 'request_full'),
      );
      expect((await requests.waiting(ws)).single.waits, isTrue);
    },
  );

  test("a session's own way to join is set and read back", () async {
    expect((await requests.joinModeOf(ws, 'demo-session-yoga-2')).own, isNull);
    expect(
      await requests.setJoinMode(
        ws,
        'demo-session-yoga-2',
        SessionJoinMode.request,
      ),
      SessionJoinMode.request,
    );
    expect(
      book.sessionOf('demo-session-yoga-2')!.join,
      SessionJoinMode.request,
    );
    expect(
      await requests.setJoinMode(ws, 'demo-session-yoga-2', null),
      SessionJoinMode.direct,
    );
  });
}
