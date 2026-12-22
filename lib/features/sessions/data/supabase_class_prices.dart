// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The prices of the classes read from the server, retried on a dropped connection as every other read is.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/data/retry.dart';
import '../domain/class_price.dart';

/// The [ClassPricePort] of a signed-in business.
class SupabaseClassPrices implements ClassPricePort {
  const SupabaseClassPrices(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<String, ClassPrice>> prices(String workspaceId, {required DateTime from, required DateTime to}) async {
    final rows = await retryTransient(
      'session_class_prices_v1',
      () => _client.rpc<Object?>('session_class_prices_v1', params: {
        'p_workspace_id': workspaceId,
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
      }),
    );
    return {
      for (final row in rows as List)
        if (ClassPrice.fromRow(row) case final price) price.sessionId: price,
    };
  }
}
