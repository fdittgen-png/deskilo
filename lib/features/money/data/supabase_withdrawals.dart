// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes bought online and their withdrawal notices on the server (class_passes_v1, class_withdraw_v1,
// session_withdrawals_v1, session_withdrawal_settle_v1). A read is retried on a dropped connection, a write is not: the
// person sends it again, and the server answers the one notice.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/withdrawal_notices.dart';

/// The server's [WithdrawalPort].
class SupabaseWithdrawals implements WithdrawalPort {
  SupabaseWithdrawals(this._client);

  final SupabaseClient _client;

  @override
  Future<List<BoughtPass>> passes(String? workspace) async => [
    for (final row in await _rows('class_passes_v1', {'p_workspace': workspace}))
      BoughtPass.fromReader(JsonReader.of(row, context: 'class_passes')),
  ];

  @override
  Future<WithdrawalNotice> send(String workspace,
          {required String requestId, required String purchase, String statement = ''}) async =>
      WithdrawalNotice.fromReader(JsonReader.of(
        await _client.rpc<Object?>('class_withdraw_v1', params: {
          'p_workspace': workspace, 'p_request_id': requestId, 'p_purchase': purchase, 'p_statement': statement,
        }),
        context: 'class_withdraw',
      ));

  @override
  Future<List<WithdrawalNotice>> notices(String workspace) async => [
    for (final row in await _rows('session_withdrawals_v1', {'p_workspace_id': workspace}))
      WithdrawalNotice.fromReader(JsonReader.of(row, context: 'session_withdrawals')),
  ];

  @override
  Future<void> settle(String workspace, {required String notice, required WithdrawalAction action, String note = ''}) =>
      _client.rpc<Object?>('session_withdrawal_settle_v1', params: {
        'p_workspace_id': workspace, 'p_notice_id': notice, 'p_action': action.wire, 'p_note': note,
      });

  Future<List<Object?>> _rows(String function, Map<String, Object?> params) async =>
      await retryTransient(function, () => _client.rpc<Object?>(function, params: params)) as List;
}
