// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sending, deciding and withdrawing a request to join a class, with recovery after a lost answer: one request id per
// intent (this person's request for this session, this decision, this withdrawal), kept until the server has answered.
// A dropped connection leaves it held, so the next attempt resends the same id and the server answers what it did the
// first time instead of acting twice. An answer or a refusal ends the intent; the next tap is a new one.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart'
    show serverErrorCode, serverErrorDetails;
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_booking_refusal.dart';
import '../domain/session_join_requests.dart';
import '../domain/session_refusal.dart';

/// The outcome of a request command: the server's answer, its refusal, or a lost answer the same command recovers.
sealed class JoinCommandOutcome {
  const JoinCommandOutcome();
}

/// The server answered.
final class JoinCommandDone extends JoinCommandOutcome {
  const JoinCommandDone(this.answer);

  final JoinRequestAnswer answer;
}

/// The server refused; [error] is worded by the sessions' refusal table.
final class JoinCommandRefused extends JoinCommandOutcome {
  const JoinCommandRefused(this.error);

  final Object error;
}

/// The answer never came: sending the same command again is safe.
final class JoinCommandLost extends JoinCommandOutcome {
  const JoinCommandLost(this.error);

  final Object error;
}

/// The commands on requests to join, over one [SessionJoinRequestPort].
class SessionJoinRequestCommands {
  SessionJoinRequestCommands(
    this._port, {
    this._newId = newRequestId,
    bool Function(Object)? isLost,
  }) : _isLost = isLost ?? leftOutcomeUnknown;

  final SessionJoinRequestPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// The request id of each intent still waiting for its answer.
  final Map<String, String> _pending = {};

  /// Sends [memberId]'s request for [sessionId], or for its course [courseSeriesId] whole; [message] is trimmed and
  /// left out when empty. One intent per session (or course) and person: a lost answer is asked for again.
  Future<JoinCommandOutcome> send(
    String workspaceId, {
    required String sessionId,
    String? courseSeriesId,
    required String memberId,
    String message = '',
  }) {
    final text = message.trim();
    return _run(
      'send:${courseSeriesId ?? sessionId}:$memberId',
      (id) => _port.send(
        workspaceId,
        requestId: id,
        // a course is asked for whole: the server takes the course and no session
        sessionId: courseSeriesId == null ? sessionId : null,
        courseSeriesId: courseSeriesId,
        memberId: memberId,
        message: text.isEmpty ? null : text,
      ),
    );
  }

  /// Accepts [joinRequestId], or declines it with an optional [reason].
  Future<JoinCommandOutcome> decide(
    String workspaceId, {
    required String joinRequestId,
    required bool accept,
    String reason = '',
  }) {
    final text = reason.trim();
    return _run(
      'decide:$joinRequestId:$accept',
      (id) => _port.decide(
        workspaceId,
        requestId: id,
        joinRequestId: joinRequestId,
        accept: accept,
        reason: accept || text.isEmpty ? null : text,
      ),
    );
  }

  /// Withdraws [joinRequestId].
  Future<JoinCommandOutcome> withdraw(
    String workspaceId, {
    required String joinRequestId,
  }) => _run(
    'withdraw:$joinRequestId',
    (id) => _port.withdraw(
      workspaceId,
      requestId: id,
      joinRequestId: joinRequestId,
    ),
  );

  Future<JoinCommandOutcome> _run(
    String intent,
    Future<JoinRequestAnswer> Function(String id) send,
  ) async {
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      final answer = await send(id);
      _pending.remove(intent);
      return JoinCommandDone(answer);
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        // the request id stays: sent again, the server answers what it did the first time
        TraceLogger.instance.warn(
          'sessions',
          'a join request command lost its answer',
          error: e,
          stackTrace: st,
        );
        return JoinCommandLost(e);
      }
      TraceLogger.instance.warn(
        'sessions',
        'a join request command was refused',
        error: e,
        stackTrace: st,
      );
      _pending.remove(intent);
      return JoinCommandRefused(e);
    }
  }
}

/// Whether [error] refused a booking because the class is joined on request: the screen then offers to ask instead.
bool refusedForRequest(Object error) =>
    SessionRefusal.of(
      serverErrorCode(error),
      serverErrorDetails(error),
    ).reason ==
    SessionBookingRefusal.requestNeeded;
