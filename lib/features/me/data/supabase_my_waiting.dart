// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What waits for the person in each of their businesses, read on the personal client and tried again on a dropped
// connection. A server that cannot answer it yet says nothing waits, so Me stays as it was there.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/retry.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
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
    } catch (e, st) {
      if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
      TraceLogger.instance.warn('me', 'this server cannot say yet what waits in each business', error: e, stackTrace: st);
      return const []; // empty-ok: an older server has no such list, and Me stays as it was there
    }
    // an answer that is no list is a failure to say, never "nothing waits"
    if (raw is! List) throw JsonShapeException('my_waiting_v1', '', 'array', '${raw.runtimeType}');
    return [for (final row in raw) BusinessWaiting.fromJson(row)];
  }
}
