// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two figures over all projects, asked of the server; each is allowed or refused there.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/kpi_projects.dart';
import 'kpi_answer.dart';

/// Asks `kpi_project_hours` and `kpi_project_margin`.
class SupabaseProjectKpiRepository implements ProjectKpiRepository {
  SupabaseProjectKpiRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ProjectHoursKpi> hours(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      projectHoursFromJson(
        await kpiAnswer(_client, 'kpi_project_hours', {'p_workspace_id': workspaceId, 'p_from': fromMonth, 'p_to': toMonth}),
      );

  @override
  Future<ProjectMarginKpi> margin(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      projectMarginFromJson(
        await kpiAnswer(_client, 'kpi_project_margin', {'p_workspace_id': workspaceId, 'p_from': fromMonth, 'p_to': toMonth}),
      );
}
