// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Asks the server what a quote or an order is estimated to earn.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/trace/trace_logger.dart';
import '../domain/sales_contribution.dart';

/// The estimate of a document from sales_contribution_v1.
class SupabaseSalesContributionReader implements SalesContributionReader {
  SupabaseSalesContributionReader(this._client);

  final SupabaseClient _client;

  @override
  Future<SalesContribution?> contribution(String workspaceId, SalesContributionSource source, String id) async {
    try {
      return SalesContribution.read(
        await _client.rpc<Object?>(
          'sales_contribution_v1',
          params: {'p_workspace_id': workspaceId, 'p_source_kind': source.name, 'p_source_id': id},
        ),
      );
    } on Object catch (e, st) {
      if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
      // an older server: the page is as it was before the question existed
      TraceLogger.instance.log(TraceLevel.info, 'money', 'the server does not know sales_contribution_v1', error: e, stackTrace: st);
      return null;
    }
  }
}
