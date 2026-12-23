// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reserving a room, moving a reservation and cancelling it, each made once however often it is confirmed. One request id
// per intent (everything the confirmation says), kept until the server has answered. A second confirmation while the first
// is under way waits for the same answer. When the answer is lost, the server is asked what became of the request; when
// it cannot say, the id stays, and the next confirmation of the same thing gets the first one's answer.
import 'dart:async';

import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_room_reservations.dart';

/// What became of a command on a room reservation.
sealed class RoomCommandOutcome {
  const RoomCommandOutcome();
}

/// The server answered.
final class RoomCommandDone extends RoomCommandOutcome {
  const RoomCommandDone(this.answer);

  final RoomReservationAnswer answer;
}

/// The server refused; [error] is worded by the sessions' refusal table.
final class RoomCommandRefused extends RoomCommandOutcome {
  const RoomCommandRefused(this.error);

  final Object error;
}

/// Nobody knows yet whether it was made: confirming the same thing again is safe.
final class RoomCommandLost extends RoomCommandOutcome {
  const RoomCommandLost();
}

/// Nothing was sent: a reservation confirmed before, whose answer was lost, had been made ([answer]). It is said before
/// another one is made, or a person who changed the time after a lost answer would hold two rooms without knowing.
final class RoomCommandEarlierMade extends RoomCommandOutcome {
  const RoomCommandEarlierMade(this.answer);

  final RoomReservationAnswer answer;
}

/// The commands on room reservations, over one [SessionRoomReservationPort].
class SessionRoomReservationCommands {
  SessionRoomReservationCommands(this._port, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? _lost;

  final SessionRoomReservationPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// No connection, or no answer in time: either way the server may have done it.
  static bool _lost(Object e) => e is TimeoutException || isTransientNetworkFailure(e);

  /// The request id of each intent whose answer never came.
  final Map<String, String> _pending = {};

  /// The answer each intent under way will have.
  final Map<String, Future<RoomCommandOutcome>> _running = {};

  /// Reserves what [request] says.
  Future<RoomCommandOutcome> reserve(String workspaceId, RoomReserveRequest request) {
    final reserves = 'reserve:$workspaceId:';
    return _once('$reserves${request.intent}', (intent) async {
      if (await _earlierMade(workspaceId, reserves, intent) case final earlier?) return earlier;
      return _run(workspaceId, intent, (id) => _port.reserve(workspaceId, requestId: id, request: request));
    });
  }

  /// Moves [reservationId] to [roomId] from [startsAt] to [endsAt].
  Future<RoomCommandOutcome> move(
    String workspaceId, {
    required String reservationId,
    required String roomId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) => _once(
    'move:$reservationId:$roomId:${startsAt.millisecondsSinceEpoch}:${endsAt.millisecondsSinceEpoch}',
    (intent) => _run(
      workspaceId,
      intent,
      (id) => _port.move(
        workspaceId,
        requestId: id,
        reservationId: reservationId,
        roomId: roomId,
        startsAt: startsAt,
        endsAt: endsAt,
      ),
    ),
  );

  /// Cancels [reservationId].
  Future<RoomCommandOutcome> cancel(String workspaceId, {required String reservationId}) => _once(
    'cancel:$reservationId',
    (intent) => _run(workspaceId, intent, (id) => _port.cancel(workspaceId, requestId: id, reservationId: reservationId)),
  );

  /// [command] for [intent], or the one already under way for it.
  Future<RoomCommandOutcome> _once(String intent, Future<RoomCommandOutcome> Function(String intent) command) =>
      _running[intent] ??= command(intent).whenComplete(() {
        // no value: a removed future returned here would be waited for by itself
        _running.remove(intent)?.ignore();
      });

  /// The reservation another intent of [reserves] turned out to have made; null when none did. An id the server does not
  /// know yet is kept: the request may still be on its way.
  Future<RoomCommandOutcome?> _earlierMade(String workspaceId, String reserves, String intent) async {
    for (final other in [..._pending.keys]) {
      if (other == intent || !other.startsWith(reserves) || _running.containsKey(other)) continue;
      final id = _pending[other];
      if (id == null) continue;
      try {
        final answer = await _port.outcome(workspaceId, id);
        if (answer == null) continue;
        _pending.remove(other);
        return RoomCommandEarlierMade(answer);
      } on Object catch (e, st) {
        TraceLogger.instance.warn('sessions', 'an earlier room reservation could not be asked about', error: e, stackTrace: st);
        return const RoomCommandLost();
      }
    }
    return null;
  }

  Future<RoomCommandOutcome> _run(
    String workspaceId,
    String intent,
    Future<RoomReservationAnswer> Function(String id) send,
  ) async {
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      final answer = await send(id);
      _pending.remove(intent);
      return RoomCommandDone(answer);
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        TraceLogger.instance.warn('sessions', 'a room reservation command lost its answer', error: e, stackTrace: st);
        return _asked(workspaceId, intent, id);
      }
      TraceLogger.instance.warn('sessions', 'a room reservation command was refused', error: e, stackTrace: st);
      _pending.remove(intent);
      return RoomCommandRefused(e);
    }
  }

  /// What the server says became of the request [id], whose answer was lost.
  Future<RoomCommandOutcome> _asked(String workspaceId, String intent, String id) async {
    try {
      final answer = await _port.outcome(workspaceId, id);
      if (answer == null) return const RoomCommandLost();
      _pending.remove(intent);
      return RoomCommandDone(answer);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the outcome of a room reservation could not be read', error: e, stackTrace: st);
      return const RoomCommandLost();
    }
  }
}
