// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5254 -- the roster works offline: a check-in or an attendance mark whose answer was lost waits on the device and is
// delivered later with the request id it was first sent with. Against a fake transport that keeps the server's rules
// (1097, 1178): a check-in delivered after the close becomes one late check-in to review, delivered twice it is still
// one; another account's queue is never sent; what waits survives a restart; a cancelled place or a right taken away
// wins over the queued command.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/sessions/application/roster_outbox.dart';
import 'package:deskilo/features/sessions/application/session_roster_commands.dart';
import 'package:deskilo/features/sessions/domain/roster_outbox.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../helpers/in_memory_roster_outbox_store.dart';

class _Dropped implements Exception {
  @override
  String toString() => 'ClientException: connection closed';
}

/// The server as the roster commands meet it: one answer per request id, the close that leaves a booked place a no-show
/// (one use spent), and one late check-in per place.
class _FakeServer implements SessionRosterPort {
  _FakeServer(this.places);

  final Map<String, RosterPlaceState> places;
  bool offline = false;

  /// The server is too slow: it stops every command and undoes it.
  bool slow = false;
  bool closed = false;
  bool mayCheckIn = true;

  /// The next late check-in is made, but its answer does not arrive.
  bool loseNextLateAnswer = false;

  final calls = <(String, String)>[];
  final _answers = <String, RosterAnswer>{};
  final corrections = <String, String>{}; // booking -> the request id that asked for it
  final penalties = <String>[];

  void close() {
    closed = true;
    for (final e in places.entries.toList()) {
      if (e.value == RosterPlaceState.booked) {
        places[e.key] = RosterPlaceState.noShow;
        penalties.add(e.key);
      }
    }
  }

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(message: 'refused', code: code, details: '{"reason": "$reason"}');

  Future<RosterAnswer> _once(String op, String requestId, RosterAnswer Function() act) async {
    calls.add((op, requestId));
    if (offline) throw _Dropped();
    if (slow) throw const PostgrestException(message: 'canceling statement due to statement timeout', code: PgCode.queryCanceled);
    return _answers[requestId] ??= act();
  }

  @override
  Future<RosterAnswer> checkIn(String workspaceId, {required String requestId, required String bookingId}) =>
      _once('in', requestId, () {
        if (!mayCheckIn) throw _refused(DkCode.dkn01, '');
        if (closed) throw _refused(DkCode.dko14, 'closed');
        if (places[bookingId] == null) throw _refused(DkCode.dko14, 'not_booked');
        places[bookingId] = RosterPlaceState.attended;
        return RosterAnswer(bookingId: bookingId, state: RosterPlaceState.attended);
      });

  @override
  Future<RosterAnswer> markAttendance(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required bool came,
  }) => _once('came', requestId, () {
    if (closed) throw _refused(DkCode.dko14, 'closed');
    places[bookingId] = came ? RosterPlaceState.booked : RosterPlaceState.noShow;
    return RosterAnswer(bookingId: bookingId, state: places[bookingId]!);
  });

  @override
  Future<RosterAnswer> reportLateCheckIn(String workspaceId, {required String requestId, required String bookingId}) async {
    final answer = await _once('late', requestId, () {
      if (!closed) throw _refused(DkCode.dko14, 'not_closed');
      if (places[bookingId] != RosterPlaceState.noShow) throw _refused(DkCode.dko14, 'not_no_show');
      corrections.putIfAbsent(bookingId, () => requestId);
      return RosterAnswer(bookingId: bookingId, state: RosterPlaceState.noShow, pending: true);
    });
    if (loseNextLateAnswer) {
      loseNextLateAnswer = false;
      throw _Dropped();
    }
    return answer;
  }

  @override
  Future<List<RosterDaySession>> day(String workspaceId, {required DateTime from, required DateTime to, bool mine = true}) =>
      throw UnimplementedError();

  @override
  Future<SessionRoster> roster(String workspaceId, String sessionId) => throw UnimplementedError();

  @override
  Future<RosterAnswer> walkIn(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  }) => throw UnimplementedError();
}

const _anna = RosterOutboxOwner(installation: 'host.test', account: 'acc-anna', workspaceId: 'ws-1');
const _ben = RosterOutboxOwner(installation: 'host.test', account: 'acc-ben', workspaceId: 'ws-1');

({SessionRosterCommands commands, RosterOutbox outbox}) _wire(
  _FakeServer server,
  RosterOutboxStore store,
  RosterOutboxOwner owner,
) {
  final outbox = RosterOutbox(store, server, isLost: (e) => e is _Dropped);
  var n = 0;
  final commands = SessionRosterCommands(
    server,
    newId: () => '${owner.account}-req-${++n}',
    isLost: (e) => e is _Dropped,
    queue: RosterCommandQueue(owner: (_) => owner, keep: outbox.queue),
  );
  return (commands: commands, outbox: outbox);
}

void main() {
  test('a lost check-in is kept with the request id it was sent with, and the place waits', () async {
    final server = _FakeServer({'b-1': RosterPlaceState.booked})..offline = true;
    final w = _wire(server, InMemoryRosterOutboxStore(), _anna);
    final outcome = await w.commands.checkIn('ws-1', bookingId: 'b-1', sessionId: 's-1');
    expect(outcome, isA<RosterCommandQueued>());
    final kept = await w.outbox.entries(_anna);
    expect(kept.single.requestId, server.calls.single.$2);
    expect((kept.single.act, kept.single.mark, kept.single.sessionId), (RosterOutboxAct.checkIn, RosterOutboxMark.unsent, 's-1'));

    server.offline = false;
    final delivery = await w.outbox.deliver(_anna);
    expect((delivery.sent, delivery.waiting), (1, 0));
    expect(server.places['b-1'], RosterPlaceState.attended);
    expect(server.calls.map((c) => c.$2).toSet(), {kept.single.requestId});
    expect(await w.outbox.entries(_anna), isEmpty);
  });

  test('a queued check-in delivered twice after the close is one correction and at most one penalty', () async {
    final server = _FakeServer({'b-1': RosterPlaceState.booked})..offline = true;
    final w = _wire(server, InMemoryRosterOutboxStore(), _anna);
    await w.commands.checkIn('ws-1', bookingId: 'b-1', sessionId: 's-1');
    server
      ..offline = false
      ..close()
      ..loseNextLateAnswer = true;

    // the late check-in is made, its answer lost: the command still waits
    final first = await w.outbox.deliver(_anna);
    expect((first.review, first.waiting), (0, 1));
    final second = await w.outbox.deliver(_anna);
    expect(second.review, 1);

    expect(server.corrections, hasLength(1));
    expect(server.penalties, hasLength(lessThanOrEqualTo(1)));
    // the same two request ids both times: the check-in's, then its correction's
    final checkIns = server.calls.where((c) => c.$1 == 'in').map((c) => c.$2).toSet();
    final lates = server.calls.where((c) => c.$1 == 'late').map((c) => c.$2).toList();
    expect(checkIns, hasLength(1));
    expect(lates, hasLength(2));
    expect(lates.toSet(), hasLength(1));

    final marked = (await w.outbox.entries(_anna)).single;
    expect(marked.mark, RosterOutboxMark.needsReview);
    // delivered again, a command under review is not sent again
    await w.outbox.deliver(_anna);
    expect(server.calls.where((c) => c.$1 == 'late'), hasLength(2));
    await w.outbox.dismiss(_anna, marked.requestId);
    expect(await w.outbox.entries(_anna), isEmpty);
  });

  test('a delivery the server was too slow for keeps the command: its first answer was lost, so nothing refused it', () async {
    final server = _FakeServer({'b-1': RosterPlaceState.booked})..offline = true;
    final w = _wire(server, InMemoryRosterOutboxStore(), _anna);
    await w.commands.checkIn('ws-1', bookingId: 'b-1', sessionId: 's-1');
    server
      ..offline = false
      ..slow = true;
    final stopped = await w.outbox.deliver(_anna);
    expect((stopped.refused, stopped.waiting), (0, 1));
    server.slow = false;
    final delivered = await w.outbox.deliver(_anna);
    expect((delivered.sent, delivered.waiting), (1, 0));
    expect(server.calls.map((c) => c.$2).toSet(), hasLength(1));
  });

  test('switching account never sends the other account\'s queue, and keeps it for its owner', () async {
    final store = InMemoryRosterOutboxStore();
    final server = _FakeServer({'b-1': RosterPlaceState.booked, 'b-2': RosterPlaceState.booked})..offline = true;
    final anna = _wire(server, store, _anna);
    await anna.commands.checkIn('ws-1', bookingId: 'b-1', sessionId: 's-1');
    server.offline = false;

    final ben = _wire(server, store, _ben);
    expect(await ben.outbox.entries(_ben), isEmpty);
    final delivery = await ben.outbox.deliver(_ben);
    expect((delivery.sent, delivery.waiting), (0, 0));
    expect(server.calls, hasLength(1)); // only Anna's first, lost send
    expect(server.places['b-1'], RosterPlaceState.booked);

    // nor another business or installation of the same account
    for (final other in const [
      RosterOutboxOwner(installation: 'host.test', account: 'acc-anna', workspaceId: 'ws-2'),
      RosterOutboxOwner(installation: 'other.test', account: 'acc-anna', workspaceId: 'ws-1'),
    ]) {
      await anna.outbox.deliver(other);
    }
    expect(server.calls, hasLength(1));

    expect((await anna.outbox.deliver(_anna)).sent, 1);
    expect(server.places['b-1'], RosterPlaceState.attended);
  });

  test('an unsent command survives a restart', () async {
    final store = InMemoryRosterOutboxStore();
    final server = _FakeServer({'b-1': RosterPlaceState.attended})..offline = true;
    await _wire(server, store, _anna).commands.markAttendance('ws-1', bookingId: 'b-1', came: false, sessionId: 's-1');

    // a new app: a new queue reading the same device
    final restarted = RosterOutbox(InMemoryRosterOutboxStore(store.value), server, isLost: (e) => e is _Dropped);
    final kept = (await restarted.entries(_anna)).single;
    expect((kept.act, kept.mark), (RosterOutboxAct.notCome, RosterOutboxMark.unsent));
    expect(kept.requestId, server.calls.single.$2);

    expect((await restarted.deliver(_anna)).waiting, 1); // still offline
    server.offline = false;
    expect((await restarted.deliver(_anna)).sent, 1);
    expect(server.places['b-1'], RosterPlaceState.noShow);
  });

  test('a cancelled place or a right taken away wins over the queued command', () async {
    final server = _FakeServer({'b-1': RosterPlaceState.booked, 'b-2': RosterPlaceState.booked})..offline = true;
    final w = _wire(server, InMemoryRosterOutboxStore(), _anna);
    await w.commands.checkIn('ws-1', bookingId: 'b-1', sessionId: 's-1');
    await w.commands.checkIn('ws-1', bookingId: 'b-2', sessionId: 's-1');
    server
      ..offline = false
      ..places.remove('b-1'); // cancelled meanwhile

    final cancelled = await w.outbox.deliver(_anna);
    expect((cancelled.sent, cancelled.refused), (1, 1));
    expect(await w.outbox.entries(_anna), isEmpty);

    server
      ..offline = true
      ..places['b-3'] = RosterPlaceState.booked;
    await w.commands.checkIn('ws-1', bookingId: 'b-3', sessionId: 's-1');
    server
      ..offline = false
      ..mayCheckIn = false;
    expect((await w.outbox.deliver(_anna)).refused, 1);
    expect(server.places['b-3'], RosterPlaceState.booked);
    expect(await w.outbox.entries(_anna), isEmpty);
  });

  test('without an owner nothing is kept: the lost answer is sent again by hand', () async {
    final server = _FakeServer({'b-1': RosterPlaceState.booked})..offline = true;
    final store = InMemoryRosterOutboxStore();
    final outbox = RosterOutbox(store, server, isLost: (e) => e is _Dropped);
    final commands = SessionRosterCommands(
      server,
      isLost: (e) => e is _Dropped,
      queue: RosterCommandQueue(owner: (_) => null, keep: outbox.queue),
    );
    final outcome = await commands.checkIn('ws-1', bookingId: 'b-1', sessionId: 's-1');
    expect(outcome, isA<RosterCommandLost>().having((o) => o is RosterCommandQueued, 'queued', isFalse));
    expect(commands.awaitsAnswer('in:b-1'), isTrue);
    expect(store.value, isNull);
  });

  test('an entry this app cannot read is kept as it is and never sent', () async {
    final store = InMemoryRosterOutboxStore('[{"act":"moon","request_id":"r-9"}]');
    final server = _FakeServer({});
    final outbox = RosterOutbox(store, server, isLost: (e) => e is _Dropped);
    await outbox.deliver(_anna);
    expect(server.calls, isEmpty);
    expect(store.value, contains('r-9'));
    expect(RosterOutboxEntry.fromJson('not a map'), isNull);
  });
}
