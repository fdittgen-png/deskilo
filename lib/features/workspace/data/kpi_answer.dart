// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One question to a figure's function on the server, with its refusals as the types the pages word.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_not_here.dart';

/// What [function] answers to [params]. A missing right is a [KpiForbidden] and a server without the function a
/// [KpiNotHere]; any other failure is the server's own.
Future<Map<String, Object?>> kpiAnswer(SupabaseClient client, String function, Map<String, Object?> params) async {
  try {
    // consumer-contract: kpi_item_margins, kpi_project_hours, kpi_project_margin, kpi_session_rows_v1, kpi_session_sale_rows_v1
    final answer = await client.rpc<Object?>(function, params: params);
    return Map<String, Object?>.from(answer! as Map);
  } on PostgrestException catch (e, st) {
    // trace-exempt: rethrown typed; the card shows it.
    if (e.code == PgCode.insufficientPrivilege || e.code == DkCode.dkn01) {
      Error.throwWithStackTrace(const KpiForbidden(), st);
    }
    if (e.code == PgCode.pgrstFunctionNotFound) Error.throwWithStackTrace(const KpiNotHere(), st);
    rethrow;
  }
}
