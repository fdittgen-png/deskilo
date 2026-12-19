// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- checking people in and marking who did not come, with recovery after a lost answer: one request id
// per intent (this booking, this action), kept until the server has answered. A dropped connection leaves it held, so the
// next tap resends the same id and gets the first answer (1097 replays it) instead of acting twice. An answer or a refusal
// ends the intent; the next tap is a new one.
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_clients.dart';
import '../domain/session_roster.dart';

/// The outcome of a roster command: the server's [answer], or [refused] with its error, or [lost] when the answer never
/// came (the same command can be sent again safely).
sealed class RosterCommandOutcome {
  const RosterCommandOutcome();
}

final class RosterCommandDone extends RosterCommandOutcome {
  const RosterCommandDone(this.answer);

  final RosterAnswer answer;
}

final class RosterCommandRefused extends RosterCommandOutcome {
  const RosterCommandRefused(this.error);

  /// The server's refusal, worded by the feature's refusal table.
  final Object error;
}

final class RosterCommandLost extends RosterCommandOutcome {
  const RosterCommandLost(this.error);

  final Object error;
}

class SessionRosterCommands {
  SessionRosterCommands(
    this._port, {
    this._newId = newRequestId,
    bool Function(Object)? isLost,
  }) : _isLost = isLost ?? isTransientNetworkFailure;

  final SessionRosterPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// The request id of each intent still waiting for its answer.
  final Map<String, String> _pending = {};

  /// Whether [intent] was sent and its answer lost.
  bool awaitsAnswer(String intent) => _pending.containsKey(intent);

  Future<RosterCommandOutcome> checkIn(
    String workspaceId, {
    required String bookingId,
  }) => _run(
    'in:$bookingId',
    (id) => _port.checkIn(workspaceId, requestId: id, bookingId: bookingId),
  );

  /// [came] false marks the person as not come; true books a no-show again.
  Future<RosterCommandOutcome> markAttendance(
    String workspaceId, {
    required String bookingId,
    required bool came,
  }) => _run(
    'came:$bookingId:$came',
    (id) => _port.markAttendance(
      workspaceId,
      requestId: id,
      bookingId: bookingId,
      came: came,
    ),
  );

  /// Asks that a no-show of a closed session counts as attended: a request validators decide.
  Future<RosterCommandOutcome> reportLateCheckIn(
    String workspaceId, {
    required String bookingId,
  }) => _run(
    'late:$bookingId',
    (id) => _port.reportLateCheckIn(workspaceId, requestId: id, bookingId: bookingId),
  );

  /// #3635 -- [client], who walks in, booked into [sessionId] and checked in in one step. The same client for the same
  /// session is one intent: resent after a lost answer, it is never booked twice.
  Future<RosterCommandOutcome> walkIn(
    String workspaceId, {
    required String sessionId,
    required ClientChoice client,
  }) => _run(
    'walk-in:$sessionId:${client.intent}',
    (id) => _port.walkIn(workspaceId, requestId: id, sessionId: sessionId, client: client),
  );

  Future<RosterCommandOutcome> _run(
    String intent,
    Future<RosterAnswer> Function(String id) send,
  ) async {
    final id = _pending[intent] ??= _newId();
    try {
      final answer = await send(id);
      _pending.remove(intent);
      return RosterCommandDone(answer);
    } on Object catch (e, st) {
      if (_isLost(e)) {
        // the request id stays: sent again, the server answers what it did the first time
        TraceLogger.instance.warn(
          'sessions',
          'a roster command lost its answer',
          error: e,
          stackTrace: st,
        );
        return RosterCommandLost(e);
      }
      TraceLogger.instance.warn(
        'sessions',
        'a roster command was refused',
        error: e,
        stackTrace: st,
      );
      _pending.remove(intent);
      return RosterCommandRefused(e);
    }
  }
}
