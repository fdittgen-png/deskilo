// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows behind the figures of the classes, from the server's two functions.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/bi_query.dart';
import '../domain/kpi_session_sales.dart';
import '../domain/session_kpi_rows.dart';
import 'kpi_answer.dart';

/// Reads them from the server.
class SupabaseSessionRowsRepository implements SessionRowsRepository {
  const SupabaseSessionRowsRepository(this._client);

  final SupabaseClient _client;

  /// What the server calls the three amounts.
  static const _measures = {
    salesInvoicedKpiId: 'invoiced',
    salesReceivedKpiId: 'received',
    sessionsValueKpiId: 'value',
  };

  @override
  Future<SessionRowsPage> page(
    String workspaceId,
    String metricId, {
    required DateTime from,
    required DateTime to,
    BiFigureFilter? filter,
    Object? after,
  }) async {
    final measure = _measures[metricId];
    final asked = {
      'p_workspace_id': workspaceId,
      'p_from': from.toUtc().toIso8601String(),
      'p_to': to.toUtc().toIso8601String(),
      'p_filter_by': ?filter?.by,
      'p_filter_value': ?filter?.value,
    };
    final answer = measure == null
        ? await kpiAnswer(_client, 'kpi_session_rows_v1', {
            ...asked,
            if (after case {'starts_at': final Object at, 'id': final Object id}) ...{
              'p_after_starts': at,
              'p_after_id': id,
            },
          })
        : await kpiAnswer(_client, 'kpi_session_sale_rows_v1', {...asked, 'p_measure': measure, 'p_after': ?after});
    return sessionRowsFromJson(answer, metricId);
  }
}
