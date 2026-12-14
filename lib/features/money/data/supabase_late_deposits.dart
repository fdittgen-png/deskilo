// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the late deposits on the server: read through `session_deposit_reconciliations_v1`, settled through
// `session_deposit_reconcile_v1`. A read is retried on a dropped connection; settling is not, and the same outcome sent
// again answers the same.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/late_deposits.dart';

class SupabaseLateDeposits implements LateDepositPort {
  SupabaseLateDeposits(this._client);

  final SupabaseClient _client;

  @override
  Future<List<LateDeposit>> list(String workspaceId) async {
    final rows = await retryTransient(
      'session_deposit_reconciliations_v1',
      () => _client.rpc<Object?>('session_deposit_reconciliations_v1', params: {'p_workspace_id': workspaceId}),
    );
    return [for (final row in rows as List) LateDeposit.fromJson(row)];
  }

  @override
  Future<void> settle(String workspaceId, {required String depositId, required LateDepositOutcome outcome}) =>
      _client.rpc<Object?>('session_deposit_reconcile_v1', params: {
        'p_workspace_id': workspaceId,
        'p_deposit_id': depositId,
        'p_outcome': outcome.wire,
        'p_note': '',
      });
}
