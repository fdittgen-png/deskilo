// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects doors a scope answers itself (the Demo's, in memory), composed
// where the app is assembled: the scope hands its doors, the app knows the
// projects and Money providers they need.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/time/clock.dart';
import '../features/money/domain/purchase.dart';
import '../features/money/domain/standalone_invoice.dart';
import '../features/money/providers/purchase_providers.dart';
import '../features/money/providers/standalone_invoice_providers.dart';
import '../features/projects/providers/project_milestone_providers.dart';
import '../features/projects/providers/project_providers.dart';
import '../features/projects/providers/project_schedule_providers.dart';
import '../features/workspace/domain/kpi_contract.dart';
import '../features/workspace/domain/kpi_projects.dart';
import '../features/workspace/providers/project_kpi_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// Overrides the projects door with [door], given Money's sales and
/// purchase commands, read when the door needs them, and the ref of the container it answers, and the door of their
/// schedules and of their milestones with [schedules] and [milestones], given that one. The hours and the margin over all
/// projects are asked of the same door, by the names [figures] gives them.
List<Override> projectsDoorFromApp(
  ProjectCommand Function(
    StandaloneInvoiceCommands Function() sales,
    PurchaseRepository Function() purchases,
    Ref ref,
  )
  door, {
  required ProjectCommand Function(ProjectCommand projects) schedules,
  required ProjectCommand Function(ProjectCommand projects) milestones,
  required ({String hours, String margin}) figures,
}) => [
  projectCommandProvider.overrideWith(
    (ref) => door(
      () => ref.read(standaloneInvoiceCommandsProvider),
      () => ref.read(purchaseRepositoryProvider),
      ref,
    ),
  ),
  projectScheduleCommandProvider.overrideWith((ref) => schedules(ref.watch(projectCommandProvider))),
  projectMilestoneCommandProvider.overrideWith((ref) => milestones(ref.watch(projectCommandProvider))),
  projectKpiRepositoryProvider.overrideWith((ref) => _DoorProjectKpis(ref, figures)),
];

/// The two figures over all projects, asked of the projects door a scope answers itself. A person without the rights of a
/// figure is refused it, as the server refuses.
class _DoorProjectKpis implements ProjectKpiRepository {
  const _DoorProjectKpis(this._ref, this._ops);

  final Ref _ref;

  /// What the door calls each figure.
  final ({String hours, String margin}) _ops;

  /// The answer of the door to [op] for the figure [kpi].
  Future<ProjectRow> _ask(String kpi, String op, String workspaceId, String from, String to) async {
    final held = {for (final p in _ref.read(myPermissionsProvider)) p.wireName};
    if (!held.containsAll(kpiDefinitionOf(kpi)!.permissions)) throw const KpiForbidden();
    final now = _ref.read(clockProvider).now();
    final answer = await _ref.read(projectCommandProvider)(workspaceId, op, {'from': from, 'to': to});
    return {...answer, 'kpi': kpi, 'version': 1, 'from': from, 'to': to, 'computed_at': now.toUtc().toIso8601String()};
  }

  @override
  Future<ProjectHoursKpi> hours(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      projectHoursFromJson(await _ask(projectHoursKpiId, _ops.hours, workspaceId, fromMonth, toMonth));

  @override
  Future<ProjectMarginKpi> margin(String workspaceId, {required String fromMonth, required String toMonth}) async =>
      projectMarginFromJson(await _ask(projectMarginKpiId, _ops.margin, workspaceId, fromMonth, toMonth));
}
