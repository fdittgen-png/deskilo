// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's four tasks on a customer, sent with recovery after a lost answer: one request id per intent (the task and
// everything that changes its outcome), kept until the server has answered, so a resend gets the first answer and never
// sells, grants, freezes or gives back twice. An answer or a refusal ends the intent: the same content sent again later
// is a new sale or a new give-back, as the person meant it.
import '../../../core/ids/request_id.dart';
import '../domain/session_desk_tasks.dart';
import 'intent_requests.dart';

/// One task as the desk fills it in: what it is, for whom, and what it names. A sale with a reason is one on credit: the
/// pass is valid at once and paid later. A sale's [from] is the later start of a membership with a price, null for today.
typedef DeskTaskDraft = ({DeskTask task, String memberId, String choice, String reason, DateTime? from, DateTime? to});

/// Sends the desk's tasks through [_port], one request id per intent until it is answered.
class DeskTaskCommands {
  DeskTaskCommands(this._port, {String Function() newId = newRequestId, bool Function(Object)? isLost})
    : _requests = IntentRequests('a desk task', newId: newId, isLost: isLost);

  final DeskTasksPort _port;
  final IntentRequests _requests;

  /// Sends [draft] in [workspaceId]. Answers null when it was done, else the server's refusal or the lost answer's
  /// error, for the form to word; after a lost answer the same draft keeps its request id.
  Future<Object?> send(String workspaceId, DeskTaskDraft draft) {
    final intent = [
      workspaceId,
      draft.task.name,
      draft.memberId,
      draft.choice,
      draft.reason.trim(),
      draft.from,
      draft.to,
    ].join('|');
    return _requests.run(intent, (id) => _sendOnce(workspaceId, id, draft));
  }

  /// Ends the monthly subscription [subscriptionId], read at [revision], from [from] on; answers as [send] does.
  Future<Object?> endSubscription(
    String workspaceId, {
    required String subscriptionId,
    required int revision,
    required DateTime from,
  }) => _requests.run(
    [workspaceId, 'endSubscription', subscriptionId, revision, from].join('|'),
    (id) => _port.endSubscription(
      workspaceId,
      requestId: id,
      subscriptionId: subscriptionId,
      revision: revision,
      from: from,
    ),
  );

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
          start: draft.from,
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
