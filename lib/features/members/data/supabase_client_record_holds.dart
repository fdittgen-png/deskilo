// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The holds on client records and the policies a record can be put under, over the server's functions. A refusal and a lost
// answer pass through untouched; only a server without the two lists is told apart here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/client_record_holds.dart';

/// The live holds, on the business's own client.
class SupabaseClientRecordHolds implements ClientRecordHoldsRepository {
  const SupabaseClientRecordHolds(this._client);

  final SupabaseClient _client;

  /// The answer of the list [rpc]; a server that does not have it is an older one.
  Future<Object?> _list(String rpc, Map<String, Object?> params) async {
    try {
      return await _client.rpc<Object?>(rpc, params: params);
    } on Object catch (error, st) {
      if (appFailureFrom(error) case Refusal(code: PgCode.pgrstFunctionNotFound)) {
        Error.throwWithStackTrace(const HoldsNotOnServer(), st);
      }
      rethrow;
    }
  }

  @override
  Future<ClientRecordHoldsPage> holds(String workspaceId, {Object? after}) async => ClientRecordHoldsPage.fromJson(
    await _list('client_record_holds_v1', {'p_workspace_id': workspaceId, 'p_after': after}),
  );

  @override
  Future<List<NamablePolicy>> policies(String workspaceId) async {
    final answer = await _list('client_record_policies_v1', {'p_workspace_id': workspaceId});
    final r = JsonReader.of(answer, context: 'client_record_policies_v1');
    return [for (final p in r.requiredList('items')) NamablePolicy.fromJson(p)];
  }

  @override
  Future<void> place(
    String workspaceId, {
    required String? recordId,
    required String reason,
    required String requestId,
  }) => _client.rpc<Object?>('client_record_hold_place_v1', params: {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_record_id': recordId,
    'p_reason': reason,
  });

  @override
  Future<void> release(String workspaceId, String holdId, {required String reason, required String requestId}) =>
      _client.rpc<Object?>('client_record_hold_release_v1', params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_hold_id': holdId,
        'p_reason': reason,
      });

  @override
  Future<void> namePolicy(
    String workspaceId,
    String recordId, {
    required int revision,
    required String policyId,
    required String requestId,
  }) => _client.rpc<Object?>('client_record_update_v1', params: {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_record_id': recordId,
    'p_expected_revision': revision,
    'p_changes': {'retention_policy_id': policyId},
  });
}
