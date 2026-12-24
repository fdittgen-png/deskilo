// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- checking people in and marking who did not come, with recovery after a lost answer: one request id
// per intent (this booking, this action), kept until the server has answered. A dropped connection leaves it held, so the
// next tap resends the same id and gets the first answer (1097 replays it) instead of acting twice. An answer or a refusal
// ends the intent; the next tap is a new one.
// #5254 -- a check-in or an attendance mark whose answer is lost goes to the roster's queue (when one is wired) under the
// same request id: it is delivered when the connection is back, and the place says "not sent yet" until then.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/roster_outbox.dart';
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

class RosterCommandLost extends RosterCommandOutcome {
  const RosterCommandLost(this.error);

  final Object error;
}

/// #5254 -- the answer was lost and the command is kept on the device: it is delivered later with the same request id.
final class RosterCommandQueued extends RosterCommandLost {
  const RosterCommandQueued(super.error);
}

class SessionRosterCommands {
  SessionRosterCommands(
    this._port, {
    this._newId = newRequestId,
    bool Function(Object)? isLost,
    this._queue,
  }) : _isLost = isLost ?? leftOutcomeUnknown;

  final SessionRosterPort _port;

  /// #5254 -- where a command whose answer was lost is kept, and who it belongs to; null: nothing is kept.
  final RosterCommandQueue? _queue;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// The request id of each intent still waiting for its answer.
  final Map<String, String> _pending = {};

  /// Whether [intent] was sent and its answer lost.
  bool awaitsAnswer(String intent) => _pending.containsKey(intent);

  /// [sessionId], when given, lets a lost answer be kept in the queue.
  Future<RosterCommandOutcome> checkIn(
    String workspaceId, {
    required String bookingId,
    String? sessionId,
  }) => _run(
    'in:$bookingId',
    (id) => _port.checkIn(workspaceId, requestId: id, bookingId: bookingId),
    keep: _keep(workspaceId, sessionId, bookingId, RosterOutboxAct.checkIn),
  );

  /// [came] false marks the person as not come; true books a no-show again.
  Future<RosterCommandOutcome> markAttendance(
    String workspaceId, {
    required String bookingId,
    required bool came,
    String? sessionId,
  }) => _run(
    'came:$bookingId:$came',
    (id) => _port.markAttendance(
      workspaceId,
      requestId: id,
      bookingId: bookingId,
      came: came,
    ),
    keep: _keep(workspaceId, sessionId, bookingId, came ? RosterOutboxAct.bookAgain : RosterOutboxAct.notCome),
  );

  Future<bool> Function(String id)? _keep(String workspaceId, String? sessionId, String bookingId, RosterOutboxAct act) {
    final queue = _queue;
    if (queue == null || sessionId == null) return null;
    return (id) async {
      final owner = queue.owner(workspaceId);
      if (owner == null) return false;
      await queue.keep(
        RosterOutboxEntry(
          requestId: id,
          correctionId: _newId(),
          act: act,
          bookingId: bookingId,
          sessionId: sessionId,
          installation: owner.installation,
          account: owner.account,
          workspaceId: workspaceId,
        ),
      );
      return true;
    };
  }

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
    Future<RosterAnswer> Function(String id) send, {
    Future<bool> Function(String id)? keep,
  }) async {
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      final answer = await send(id);
      _pending.remove(intent);
      return RosterCommandDone(answer);
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        // the request id stays: sent again, the server answers what it did the first time
        TraceLogger.instance.warn(
          'sessions',
          'a roster command lost its answer',
          error: e,
          stackTrace: st,
        );
        // #5254 -- kept on the device, the queue owns the request id from now on
        if (keep != null && await _kept(keep, id)) {
          _pending.remove(intent);
          return RosterCommandQueued(e);
        }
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

  Future<bool> _kept(Future<bool> Function(String id) keep, String id) async {
    try {
      return await keep(id);
    } on Object catch (e, st) {
      // not kept: the tap stays a lost answer, sent again by hand with the same id
      TraceLogger.instance.warn('sessions', 'a roster command could not be kept on the device', error: e, stackTrace: st);
      return false;
    }
  }
}

/// #5254 -- where the roster's commands are kept while unsent: the signed-in owner of a business (null: nobody, nothing
/// is kept), and the step that keeps one.
class RosterCommandQueue {
  const RosterCommandQueue({required this.owner, required this.keep});

  final RosterOutboxOwner? Function(String workspaceId) owner;
  final Future<void> Function(RosterOutboxEntry entry) keep;
}
