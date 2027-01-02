// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's four tasks on the server: the pass sale, the free grant and the freeze the studio already had, and the
// give-back of a session. Each sends the request id of its intent, so a resend after a lost answer is answered once.
// Nothing is retried here: a write is sent again only by the person, with the same request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, isoDay;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/session_desk_tasks.dart';

/// Sends the desk's tasks to the server's commands.
class SupabaseDeskTasks implements DeskTasksPort {
  SupabaseDeskTasks(this._client);

  final SupabaseClient _client;

  /// Sold `settled` the pass waits for its invoice to be paid; with [creditReason] it is sold on credit and valid at once,
  /// which the server allows whoever manages the billing. A start is sent only when one was chosen: without it the server
  /// takes its own today.
  @override
  Future<void> sell(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    String? creditReason,
    DateTime? start,
  }) => _client.rpc<Object?>(
    'session_entitlement_sell_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_holder': holderId,
      'p_product_id': productId,
      'p_policy': creditReason == null ? 'settled' : 'credit',
      'p_reason': creditReason?.trim(),
      if (start != null) 'p_start': isoDay(start),
    },
  );

  @override
  Future<void> grant(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    required String reason,
  }) => _client.rpc<Object?>(
    'session_entitlement_grant_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_holder': holderId,
      'p_product_id': productId,
      'p_reason': reason.trim(),
    },
  );

  @override
  Future<void> freeze(
    String workspaceId, {
    required String requestId,
    required String entitlementId,
    required DateTime from,
    required DateTime to,
  }) => _client.rpc<Object?>(
    'session_entitlement_freeze_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_entitlement_id': entitlementId,
      'p_from': isoDay(from),
      'p_to': isoDay(to),
    },
  );

  /// Reads the sessions left from the answer: the server restores the entitlement, and no amount is in it.
  @override
  Future<DeskGiveBackDone> giveBack(
    String workspaceId, {
    required String requestId,
    required String useId,
    required String reason,
  }) async {
    final answer = await _client.rpc<Object?>(
      'session_entitlement_give_back_v1',
      params: {'p_workspace_id': workspaceId, 'p_request_id': requestId, 'p_use_id': useId, 'p_reason': reason.trim()},
    );
    final r = JsonReader.of(answer, context: 'session_entitlement_give_back_v1');
    return (sessionsLeft: r.intOrNull('sessions_left'), replayed: r.isTrue('replayed'));
  }

  /// Cancels the subscription from [from]; what was invoiced before that day stays.
  @override
  Future<void> endSubscription(
    String workspaceId, {
    required String requestId,
    required String subscriptionId,
    required int revision,
    required DateTime from,
  }) => _client.rpc<Object?>(
    'session_subscription_change_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_subscription_id': subscriptionId,
      'p_expected_revision': revision,
      'p_action': 'cancel',
      'p_from': isoDay(from),
    },
  );
}
