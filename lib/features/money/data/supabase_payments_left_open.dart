// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Asks the server which payments left an invoice open.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/trace/trace_logger.dart';
import '../domain/payment_left_open.dart';

/// The list of payments_left_open_v1.
class SupabasePaymentsLeftOpen implements PaymentsLeftOpenReader {
  const SupabasePaymentsLeftOpen(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PaymentLeftOpen>> leftOpen(String workspaceId) async {
    try {
      final rows = await _client.rpc<List<dynamic>>('payments_left_open_v1', params: {'p_workspace_id': workspaceId});
      return [for (final row in rows) PaymentLeftOpen.fromJson(row)];
    } on Object catch (e, st) {
      if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
      // an older server tells nobody: the page is as it was before the question existed
      TraceLogger.instance.log(TraceLevel.info, 'money', 'the server does not know payments_left_open_v1', error: e, stackTrace: st);
      return const [];
    }
  }
}
