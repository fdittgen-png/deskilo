// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's tasks in memory, for the tests: each call is kept as it was sent, and [refuse] stands for a refusal of the
// server (a right taken away, a rule of the pass) so a test sees what the desk says and that nothing was kept.
import 'package:deskilo/features/sessions/domain/session_desk_tasks.dart';

/// One task as it was sent: what it was, its request id, and what it named.
typedef SentDeskTask = ({DeskTask task, String requestId, Map<String, Object?> args});

/// Keeps the desk's tasks it is sent, or refuses every one with [refuse].
class InMemoryDeskTasks implements DeskTasksPort {
  InMemoryDeskTasks({this.refuse, this.sessionsLeft = 1});

  /// Thrown by every call while set, as the server's refusal would be.
  Exception? refuse;

  /// What a give-back answers as the sessions now left.
  final int? sessionsLeft;

  /// The tasks sent and kept, oldest first.
  final List<SentDeskTask> sent = [];

  /// The subscriptions ended, as each was asked, oldest first.
  final List<Map<String, Object?>> ended = [];

  @override
  Future<void> endSubscription(
    String workspaceId, {
    required String requestId,
    required String subscriptionId,
    required int revision,
    required DateTime from,
  }) async {
    if (refuse case final error?) throw error;
    ended.add({'request': requestId, 'subscription': subscriptionId, 'revision': revision, 'from': from});
  }

  void _keep(DeskTask task, String requestId, Map<String, Object?> args) {
    if (refuse case final error?) throw error;
    sent.add((task: task, requestId: requestId, args: args));
  }

  @override
  Future<void> sell(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    String? creditReason,
    DateTime? start,
  }) async => _keep(
    DeskTask.sell,
    requestId,
    {'holder': holderId, 'product': productId, 'credit': ?creditReason, 'start': ?start},
  );

  @override
  Future<void> grant(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    required String reason,
  }) async => _keep(DeskTask.grant, requestId, {'holder': holderId, 'product': productId, 'reason': reason});

  @override
  Future<void> freeze(
    String workspaceId, {
    required String requestId,
    required String entitlementId,
    required DateTime from,
    required DateTime to,
  }) async => _keep(DeskTask.freeze, requestId, {'entitlement': entitlementId, 'from': from, 'to': to});

  /// A request id sent before answers as a replay, as the server's ledger does.
  @override
  Future<DeskGiveBackDone> giveBack(
    String workspaceId, {
    required String requestId,
    required String useId,
    required String reason,
  }) async {
    if (refuse case final error?) throw error;
    final replayed = sent.any((s) => s.requestId == requestId);
    if (!replayed) _keep(DeskTask.giveBack, requestId, {'use': useId, 'reason': reason});
    return (sessionsLeft: sessionsLeft, replayed: replayed);
  }
}
