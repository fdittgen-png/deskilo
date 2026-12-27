// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures over the projects: where they come from (another source in tests and in the demonstration), and one read for
// each figure, business and months.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/supabase_kpi_repository.dart';
import '../data/supabase_project_kpi_repository.dart';
import '../domain/kpi_projects.dart';
import 'kpi_providers.dart';
import 'operation_context_providers.dart';

part 'project_kpi_providers.g.dart';

/// Where the figures over the projects come from.
@Riverpod(keepAlive: true)
ProjectKpiRepository projectKpiRepository(Ref ref) =>
    SupabaseProjectKpiRepository(ref.watch(selectedWorkspaceClientProvider));

/// The hours over the projects of [workspaceId] in whole months; read again when the reader's rights change.
@Riverpod(retry: kpiRetry)
Future<ProjectHoursKpi> projectHoursFigure(Ref ref, String workspaceId, String fromMonth, String toMonth) {
  watchReaderRights(ref);
  return ref.watch(projectKpiRepositoryProvider).hours(workspaceId, fromMonth: fromMonth, toMonth: toMonth);
}

/// The margin over the projects of [workspaceId] in whole months; read again when the reader's rights change.
@Riverpod(retry: kpiRetry)
Future<ProjectMarginKpi> projectMarginFigure(Ref ref, String workspaceId, String fromMonth, String toMonth) {
  watchReaderRights(ref);
  return ref.watch(projectKpiRepositoryProvider).margin(workspaceId, fromMonth: fromMonth, toMonth: toMonth);
}
