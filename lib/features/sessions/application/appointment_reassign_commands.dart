// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's reassignment of an appointment, sent with recovery after a lost answer: one request id per intent (the
// appointment, the practitioner and the room), kept until the server has answered, so a resend gets the first answer
// and never reassigns twice. An answer or a refusal ends the intent: the same choice sent again later is a new request.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/appointment_reassign.dart';

/// One reassignment as the desk fills it in: the appointment, whom it goes to, and the room (null: the one it has).
typedef ReassignDraft = ({String sessionId, String practitionerId, String? roomId});

/// Sends reassignments through [_port], one request id per intent until it is answered.
class AppointmentReassignCommands {
  AppointmentReassignCommands(this._port, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? leftOutcomeUnknown;

  final AppointmentReassignPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;
  final Map<String, String> _pending = {};

  /// Sends [draft] in [workspaceId]. Answers null when it was done, else the server's refusal or the lost answer's
  /// error, for the form to word; after a lost answer the same draft keeps its request id.
  Future<Object?> send(String workspaceId, ReassignDraft draft) async {
    final intent = [workspaceId, draft.sessionId, draft.practitionerId, draft.roomId].join('|');
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      await _port.reassign(
        workspaceId,
        requestId: id,
        sessionId: draft.sessionId,
        practitionerId: draft.practitionerId,
        roomId: draft.roomId,
      );
      _pending.remove(intent);
      return null;
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        TraceLogger.instance.warn('sessions', 'a reassignment lost its answer', error: e, stackTrace: st);
        return afterUnknown(e, earlier: again);
      }
      TraceLogger.instance.warn('sessions', 'a reassignment was refused', error: e, stackTrace: st);
      _pending.remove(intent);
      return e;
    }
  }
}
