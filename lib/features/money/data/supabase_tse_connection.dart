// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the TSE connection behind the port: `counter_tse_status_v1`, `counter_tse_connect_v1` and
// `counter_tse_disconnect_v1` (migration 1067), called as the person. A refusal is thrown as the server sent it.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/tse_connection.dart';

class SupabaseTseConnection implements TseConnectionPort {
  SupabaseTseConnection(this._client);

  final SupabaseClient _client;

  @override
  Future<TseStatus> status(String workspaceId) async => TseStatus.fromJson(
    await _client.rpc<Object?>(
      'counter_tse_status_v1',
      params: {'p_workspace_id': workspaceId},
    ),
  );

  @override
  Future<TseStatus> connect(
    String workspaceId, {
    required String tssId,
    required TseEnvironment environment,
    required Map<String, String> secrets,
  }) async => TseStatus.fromJson(
    await _client.rpc<Object?>(
      'counter_tse_connect_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_tss_id': tssId,
        'p_environment': environment.wire,
        'p_secrets': {
          for (final e in secrets.entries)
            if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
        },
      },
    ),
  );

  @override
  Future<TseStatus> disconnect(String workspaceId) async => TseStatus.fromJson(
    await _client.rpc<Object?>(
      'counter_tse_disconnect_v1',
      params: {'p_workspace_id': workspaceId},
    ),
  );
}
