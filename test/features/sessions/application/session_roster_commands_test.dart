// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 -- the state rules of a roster (in memory, as 1097 keeps them) and the recovery after a lost answer: the same tap
// is sent again with the same request id and the first answer comes back; an answer or a refusal ends the intent. A
// no-show of a closed session is reported as checked in late (1178): a request that waits for a decision, one per intent.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/features/sessions/application/session_roster_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _now = DateTime(2026, 12, 4, 10);

InMemorySessionRoster _roster({DateTime? now}) {
  final seed = demoSessionRosters(_now);
  return InMemorySessionRoster(
    sessions: seed.sessions,
    mine: seed.mine,
    now: () => now ?? _now,
  );
}

const _yoga = 'demo-roster-session-yoga';
const _camille = 'demo-roster-booking-camille'; // attended
const _hugo = 'demo-roster-booking-hugo'; // no_show
const _jade = 'demo-roster-booking-jade'; // booked
const _nina =
    'demo-roster-booking-nina'; // held, in a session that has not started
const _lea = 'demo-roster-booking-lea'; // no_show, in a closed session
const _max = 'demo-roster-booking-max'; // attended, in a closed session

Future<RosterPlaceState> _stateOf(
  InMemorySessionRoster r,
  String booking,
) async => (await r.roster('ws-1', _yoga)).places
    .followedBy((await r.roster('ws-1', 'demo-roster-session-pilates')).places)
    .firstWhere((p) => p.bookingId == booking)
    .state;

Matcher _refusedWith(String reason) => isA<PostgrestException>()
    .having((e) => e.code, 'code', DkCode.dko14)
    .having((e) => e.details, 'reason', contains(reason));

void main() {
  test('the Demo day holds each state once, and "mine" leaves the other practitioner out', () async {
    final r = _roster();
    final from = DateTime(2026, 12, 4);
    final to = DateTime(2026, 12, 5);
    final mine = await r.day('ws-1', from: from, to: to);
    final all = await r.day('ws-1', from: from, to: to, mine: false);
    expect(mine, hasLength(2));
    expect(all, hasLength(4));
    expect(all.where((s) => s.state == RosterSessionState.completed), hasLength(1));
    final yoga = mine.firstWhere((s) => s.id == _yoga);
    expect((yoga.attended, yoga.booked, yoga.capacity), (1, 3, 12));
  });

  test('check in takes a booked, a held and a no-show place to attended; attended stays attended', () async {
    final r = _roster();
    expect(
      (await r.checkIn('ws-1', requestId: 'a', bookingId: _jade)).state,
      RosterPlaceState.attended,
    );
    expect(
      (await r.checkIn('ws-1', requestId: 'b', bookingId: _hugo)).state,
      RosterPlaceState.attended,
    );
    expect(
      (await r.checkIn('ws-1', requestId: 'c', bookingId: _nina)).state,
      RosterPlaceState.attended,
    );
    expect(
      (await r.checkIn('ws-1', requestId: 'd', bookingId: _camille)).state,
      RosterPlaceState.attended,
    );
    expect(await _stateOf(r, _jade), RosterPlaceState.attended);
  });

  test('not come, and back to booked; after the start only', () async {
    final r = _roster();
    expect(
      (await r.markAttendance(
        'ws-1',
        requestId: 'a',
        bookingId: _jade,
        came: false,
      )).state,
      RosterPlaceState.noShow,
    );
    expect(
      (await r.markAttendance(
        'ws-1',
        requestId: 'b',
        bookingId: _hugo,
        came: true,
      )).state,
      RosterPlaceState.booked,
    );
    expect(
      (await r.markAttendance(
        'ws-1',
        requestId: 'c',
        bookingId: _camille,
        came: true,
      )).state,
      RosterPlaceState.attended,
      reason: 'a person who came stays attended',
    );
    await expectLater(
      _roster(
        now: DateTime(2026, 12, 4, 8),
      ).markAttendance('ws-1', requestId: 'd', bookingId: _nina, came: false),
      throwsA(_refusedWith('too_early')),
    );
  });

  test(
    'an unknown booking is refused, and the same request answers the same',
    () async {
      final r = _roster();
      await expectLater(
        r.checkIn('ws-1', requestId: 'x', bookingId: 'nobody'),
        throwsA(_refusedWith('unknown')),
      );
      final first = await r.checkIn(
        'ws-1',
        requestId: 'same',
        bookingId: _jade,
      );
      final again = await r.checkIn(
        'ws-1',
        requestId: 'same',
        bookingId: _jade,
      );
      expect(first.replayed, isFalse);
      expect(again.replayed, isTrue);
      expect(again.state, first.state);
    },
  );

  test('a closed session takes nobody in and marks nobody', () async {
    final seed = demoSessionRosters(_now);
    final closed = seed.sessions.first;
    final r = InMemorySessionRoster(
      sessions: [
        SessionRoster(
          sessionId: closed.sessionId,
          startsAt: closed.startsAt,
          endsAt: closed.endsAt,
          state: RosterSessionState.completed,
          service: closed.service,
          practitioner: closed.practitioner,
          capacity: closed.capacity,
          places: closed.places,
        ),
      ],
      mine: {closed.sessionId},
      now: () => _now,
    );
    await expectLater(
      r.checkIn('ws-1', requestId: 'a', bookingId: _jade),
      throwsA(_refusedWith('closed')),
    );
    await expectLater(
      r.markAttendance('ws-1', requestId: 'b', bookingId: _jade, came: false),
      throwsA(_refusedWith('closed')),
    );
  });

  test('a late check-in is reported for a no-show of a closed session only, and waits for a decision', () async {
    final r = _roster();
    final sent = await r.reportLateCheckIn('ws-1', requestId: 'l1', bookingId: _lea);
    expect((sent.pending, sent.state), (true, RosterPlaceState.noShow));
    final again = await r.reportLateCheckIn('ws-1', requestId: 'l1', bookingId: _lea);
    expect((again.replayed, again.pending), (true, true), reason: 'the same request answers the same');
    expect(
      (await r.roster('ws-1', 'demo-roster-session-stretch')).places.firstWhere((p) => p.bookingId == _lea).state,
      RosterPlaceState.noShow,
      reason: 'nothing moves before validators decide',
    );
    await expectLater(
      r.reportLateCheckIn('ws-1', requestId: 'l2', bookingId: _max),
      throwsA(_refusedWith('not_no_show')),
    );
    await expectLater(
      r.reportLateCheckIn('ws-1', requestId: 'l3', bookingId: _hugo),
      throwsA(_refusedWith('not_closed')),
      reason: 'while the attendance is open the person is checked in instead',
    );
  });

  test('a late check-in whose answer was lost is sent again with the same request', () async {
    final port = _Dropping(_roster());
    var n = 0;
    final commands = SessionRosterCommands(port, newId: () => 'id-${n++}', isLost: (e) => e is _Lost);
    port.drops = 1;
    expect(await commands.reportLateCheckIn('ws-1', bookingId: _lea), isA<RosterCommandLost>());
    expect(commands.awaitsAnswer('late:$_lea'), isTrue);
    final done = await commands.reportLateCheckIn('ws-1', bookingId: _lea);
    expect((done as RosterCommandDone).answer.pending, isTrue);
    expect(port.requestIds, ['id-0', 'id-0']);
    expect(await commands.reportLateCheckIn('ws-1', bookingId: _max), isA<RosterCommandRefused>());
    expect(commands.awaitsAnswer('late:$_max'), isFalse);
  });

  test('a lost answer keeps the request id; the resend gets the first answer; a refusal ends the intent', () async {
    final inner = _roster();
    final port = _Dropping(inner);
    var n = 0;
    final commands = SessionRosterCommands(
      port,
      newId: () => 'id-${n++}',
      isLost: (e) => e is _Lost,
    );
    port.drops = 1;
    final lost = await commands.checkIn('ws-1', bookingId: _jade);
    expect(lost, isA<RosterCommandLost>());
    expect(commands.awaitsAnswer('in:$_jade'), isTrue);
    final done = await commands.checkIn('ws-1', bookingId: _jade);
    expect(done, isA<RosterCommandDone>());
    expect(
      (done as RosterCommandDone).answer.replayed,
      isTrue,
      reason: 'the server had already acted',
    );
    expect(port.requestIds, ['id-0', 'id-0']);
    expect(commands.awaitsAnswer('in:$_jade'), isFalse);
    final refused = await commands.checkIn('ws-1', bookingId: 'nobody');
    expect(refused, isA<RosterCommandRefused>());
    expect(commands.awaitsAnswer('in:nobody'), isFalse);
  });
}

/// The in-memory roster whose answers can be lost on the way back: the server did the work, the app never heard.
class _Dropping implements SessionRosterPort {
  _Dropping(this.inner);

  final SessionRosterPort inner;
  int drops = 0;
  final List<String> requestIds = [];

  @override
  Future<List<RosterDaySession>> day(
    String w, {
    required DateTime from,
    required DateTime to,
    bool mine = true,
  }) => inner.day(w, from: from, to: to, mine: mine);

  @override
  Future<SessionRoster> roster(String w, String sessionId) =>
      inner.roster(w, sessionId);

  @override
  Future<RosterAnswer> checkIn(
    String w, {
    required String requestId,
    required String bookingId,
  }) async {
    requestIds.add(requestId);
    final answer = await inner.checkIn(
      w,
      requestId: requestId,
      bookingId: bookingId,
    );
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return answer;
  }

  @override
  Future<RosterAnswer> markAttendance(
    String w, {
    required String requestId,
    required String bookingId,
    required bool came,
  }) => inner.markAttendance(
    w,
    requestId: requestId,
    bookingId: bookingId,
    came: came,
  );

  @override
  Future<RosterAnswer> reportLateCheckIn(
    String w, {
    required String requestId,
    required String bookingId,
  }) async {
    requestIds.add(requestId);
    final answer = await inner.reportLateCheckIn(w, requestId: requestId, bookingId: bookingId);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return answer;
  }

  @override
  Future<RosterAnswer> walkIn(
    String w, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  }) async {
    requestIds.add(requestId);
    final answer = await inner.walkIn(w, requestId: requestId, sessionId: sessionId, client: client);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return answer;
  }
}

class _Lost implements Exception {
  const _Lost();
}
