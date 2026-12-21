// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk on the server: `session_desk_customers_v1`, which scopes the answer to the caller's
// rights. The read is retried on a dropped connection; it changes nothing.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_desk_customers.dart';

/// Reads the desk's customers through the server's scoped read.
class SupabaseDeskCustomers implements DeskCustomersPort {
  SupabaseDeskCustomers(this._client);

  final SupabaseClient _client;

  @override
  Future<DeskCustomers> read(String workspaceId) async => DeskCustomers.fromJson(
    await retryTransient(
      'session_desk_customers_v1',
      () => _client.rpc<Object?>('session_desk_customers_v1', params: {'p_workspace_id': workspaceId}),
    ),
  );
}
