// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2583 — the overview's own figures over Supabase (0536).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_overview.dart';

class SupabaseOverviewKpiRepository implements OverviewKpiRepository {
  SupabaseOverviewKpiRepository(this._client);

  final SupabaseClient _client;

  static const _functions = {
    'people.active_memberships_current': 'kpi_memberships_current',
    'sales.overdue_receivables': 'kpi_overdue_receivables',
    'operations.pending_actions_current': 'kpi_pending_actions_current',
    classPlacesKpiId: 'kpi_class_places',
    passesEndingKpiId: 'kpi_passes_ending',
    openReceivablesKpiId: 'kpi_open_receivables',
    counterTodayKpiId: 'kpi_counter_today',
    openQuotesKpiId: 'kpi_open_quotes',
    openPayablesKpiId: 'kpi_open_payables',
    appointmentsAheadKpiId: 'kpi_appointments_ahead',
    stockBelowMinimumKpiId: 'kpi_stock_below_minimum',
  };

  @override
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    final fn = _functions[kpiId];
    if (fn == null) throw KpiUnavailable('no reader for $kpiId');
    final Object? row;
    try {
      row = await _client.rpc<Object?>(
        fn,
        params: {
          'p_workspace_id': workspaceId,
          'p_from': fromMonth,
          'p_to': toMonth,
        },
      );
    } on PostgrestException catch (e, st) {
      // trace-exempt: rethrown typed; the card shows it.
      // a function the business has switched off reads as a right it does not have
      if (e.code == PgCode.insufficientPrivilege || e.code == DkCode.dkn01) {
        Error.throwWithStackTrace(const KpiForbidden(), st);
      }
      // a server from before this figure: nothing to read again
      if (e.code == PgCode.pgrstFunctionNotFound) {
        Error.throwWithStackTrace(const KpiUnavailable('older_server'), st);
      }
      rethrow;
    }
    return overviewFigureFromJson(Map<String, Object?>.from(row! as Map));
  }
}
