// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The commands on room reservations: two confirmations at once are one request; a move or a cancelling whose answer was
// lost is asked about, and asked for again under the same request id while nobody can say; after an answer the next one is
// new; a refusal is not taken for a lost answer.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/application/session_room_reservation_commands.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';
const _answer = RoomReservationAnswer(reservationId: 'r', state: RoomReservationState.reserved);

/// A server that answers each command as told, and keeps the ids it was sent.
class _Server implements SessionRoomReservationPort {
  final List<String> ids = [];
  final Set<String> made = {};
  Object? fails;
  bool silent = false, makes = true;

  Future<RoomReservationAnswer> _command(String id) async {
    ids.add(id);
    await Future<void>.delayed(Duration.zero);
    if (makes) made.add(id);
    if (fails case final e?) return Future.error(e);
    return _answer;
  }

  @override
  Future<RoomReservationAnswer> move(String workspaceId,
          {required String requestId, required String reservationId, required String roomId, required DateTime startsAt,
          required DateTime endsAt}) =>
      _command(requestId);

  @override
  Future<RoomReservationAnswer> cancel(String workspaceId, {required String requestId, required String reservationId}) =>
      _command(requestId);

  @override
  Future<RoomReservationAnswer?> outcome(String workspaceId, String requestId) async {
    if (silent) throw TimeoutException('no answer');
    return made.contains(requestId) ? _answer : null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late _Server server;
  late SessionRoomReservationCommands commands;
  final from = DateTime.utc(2026, 5, 14, 9);

  setUp(() {
    server = _Server();
    var next = 0;
    commands = SessionRoomReservationCommands(server, newId: () => 'id-${++next}');
  });

  Future<RoomCommandOutcome> cancel() => commands.cancel(_ws, reservationId: 'r');
  Future<RoomCommandOutcome> move() => commands.move(_ws,
      reservationId: 'r', roomId: 'a', startsAt: from, endsAt: from.add(const Duration(hours: 1)));

  for (final (name, command) in [('move', move), ('cancelling', cancel)]) {
    test('a $name confirmed twice at once is one request; the next one is new', () async {
      final both = await Future.wait([command(), command()]);
      expect(both, everyElement(isA<RoomCommandDone>()));
      expect(server.ids, ['id-1']);
      await command();
      expect(server.ids, ['id-1', 'id-2']);
    });

    test('a $name whose answer was lost is asked about, not sent again', () async {
      server.fails = TimeoutException('no answer');
      expect(await command(), isA<RoomCommandDone>());
      expect(server.ids, ['id-1']);
    });

    test('a $name nobody can speak for keeps its request id until it is answered', () async {
      server
        ..fails = Exception('SocketException: failed')
        ..silent = true;
      expect(await command(), isA<RoomCommandLost>());
      server.fails = null;
      expect(await command(), isA<RoomCommandDone>());
      expect(server.ids, ['id-1', 'id-1']);
    });
  }

  test('a refusal is an answer: it is given as it came, and the next confirmation is a new request', () async {
    const refusal = PostgrestException(message: 'refused', code: DkCode.dko17, details: '{"reason": "over"}');
    server
      ..fails = refusal
      ..makes = false;
    expect((await cancel() as RoomCommandRefused).error, same(refusal));
    await cancel();
    expect(server.ids, ['id-1', 'id-2']);
  });
}
