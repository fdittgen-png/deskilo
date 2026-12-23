// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What waits for the person in each of their businesses, read on the personal client and tried again on a dropped
// connection. A server that cannot answer it yet says nothing waits, so Me stays as it was there.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/schema_version.dart' show isMissingFunction;
import '../../../core/data/retry.dart';
import '../domain/my_waiting.dart';

/// [MyWaitingPort] over this server's `my_waiting_v1`.
class SupabaseMyWaiting implements MyWaitingPort {
  const SupabaseMyWaiting(this._client);

  final SupabaseClient _client;

  @override
  Future<List<BusinessWaiting>> read() async {
    final Object? raw;
    try {
      raw = await retryTransient('my_waiting_v1', () => _client.rpc<Object?>('my_waiting_v1'));
    } on PostgrestException catch (e) {
      // trace-exempt: an older server without the function; any other failure goes on to the reader.
      if (isMissingFunction(e)) return const [];
      rethrow;
    }
    // an answer that is no list is a failure to say, never "nothing waits"
    if (raw is! List) throw JsonShapeException('my_waiting_v1', '', 'array', '${raw.runtimeType}');
    return [for (final row in raw) BusinessWaiting.fromJson(row)];
  }
}
