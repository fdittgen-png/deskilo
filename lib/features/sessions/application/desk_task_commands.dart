// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's four tasks on a customer, sent with recovery after a lost answer: one request id per intent (the task and
// everything that changes its outcome), kept until the server has answered, so a resend gets the first answer and never
// sells, grants, freezes or gives back twice. An answer or a refusal ends the intent: the same content sent again later
// is a new sale or a new give-back, as the person meant it.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_desk_tasks.dart';

/// One task as the desk fills it in: what it is, for whom, and what it names. A sale with a reason is one on credit: the
/// pass is valid at once and paid later.
typedef DeskTaskDraft = ({DeskTask task, String memberId, String choice, String reason, DateTime? from, DateTime? to});

/// Sends the desk's tasks through [_port], one request id per intent until it is answered.
class DeskTaskCommands {
  DeskTaskCommands(this._port, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? leftOutcomeUnknown;

  final DeskTasksPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;
  final Map<String, String> _pending = {};

  /// Sends [draft] in [workspaceId]. Answers null when it was done, else the server's refusal or the lost answer's
  /// error, for the form to word; after a lost answer the same draft keeps its request id.
  Future<Object?> send(String workspaceId, DeskTaskDraft draft) async {
    final intent = [
      workspaceId,
      draft.task.name,
      draft.memberId,
      draft.choice,
      draft.reason.trim(),
      draft.from,
      draft.to,
    ].join('|');
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      await _sendOnce(workspaceId, id, draft);
      _pending.remove(intent);
      return null;
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        TraceLogger.instance.warn('sessions', 'a desk task lost its answer', error: e, stackTrace: st);
        return afterUnknown(e, earlier: again);
      }
      TraceLogger.instance.warn('sessions', 'a desk task was refused', error: e, stackTrace: st);
      _pending.remove(intent);
      return e;
    }
  }

  /// The port's call for [draft]'s task under the request id [id].
  Future<void> _sendOnce(String workspaceId, String id, DeskTaskDraft draft) async {
    final reason = draft.reason.trim();
    switch (draft.task) {
      case DeskTask.sell:
        await _port.sell(
          workspaceId,
          requestId: id,
          holderId: draft.memberId,
          productId: draft.choice,
          creditReason: reason.isEmpty ? null : reason,
        );
      case DeskTask.grant:
        await _port.grant(
          workspaceId,
          requestId: id,
          holderId: draft.memberId,
          productId: draft.choice,
          reason: reason,
        );
      case DeskTask.freeze:
        await _port.freeze(workspaceId, requestId: id, entitlementId: draft.choice, from: draft.from!, to: draft.to!);
      case DeskTask.giveBack:
        await _port.giveBack(workspaceId, requestId: id, useId: draft.choice, reason: reason);
    }
  }
}
