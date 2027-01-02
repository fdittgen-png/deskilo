// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person's own end of their monthly subscription on the server, which judges whose it is and sets its last day.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/session_holdings.dart';

/// Sends the end to the server's command. Nothing is retried here: the person sends it again, with the same request id.
class SupabaseOwnSubscriptions implements OwnSubscriptionsPort {
  SupabaseOwnSubscriptions(this._client);

  final SupabaseClient _client;

  @override
  Future<DateTime?> end(String workspaceId, {required String requestId, required String subscriptionId}) async {
    final answer = await _client.rpc<Object?>(
      'session_subscription_end_v1',
      params: {'p_workspace_id': workspaceId, 'p_request_id': requestId, 'p_subscription_id': subscriptionId},
    );
    final day = JsonReader.of(answer, context: 'session_subscription_end_v1').stringOrNull('end_date');
    return day == null ? null : DateTime.parse(day);
  }
}
