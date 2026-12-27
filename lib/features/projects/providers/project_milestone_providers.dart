// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_milestone_actions.dart';
import '../data/project_command.dart';
import '../data/project_milestone_repository.dart';
import '../domain/project_milestone.dart';
import 'project_providers.dart' show projectCommandProvider;

/// The milestones' door of the selected workspace's server; the Demo answers it from memory.
final projectMilestoneCommandProvider = Provider<ProjectCommand>((ref) {
  final client = ref.watch(selectedWorkspaceClientProvider);
  return (w, op, data) async =>
      await client.rpc<ProjectRow>('project_milestone_v1', params: {'w': w, 'op': op, 'data': data});
});

/// The milestones of the selected workspace, read and changed through its doors.
final _projectMilestoneRepositoryProvider = Provider<ProjectMilestoneRepository>(
  (ref) => ProjectMilestoneRepository(ref.watch(projectCommandProvider), ref.watch(projectMilestoneCommandProvider)),
);

/// The milestones of one project; none, and nothing asked for, while the function is off.
final projectMilestonesProvider = FutureProvider.autoDispose
    .family<List<ProjectMilestone>, ({String workspaceId, String project})>((ref, key) async {
      final on = ref.watch(
        enabledFeaturesSyncProvider.select((features) => features.contains(WorkspaceFeature.projectMilestones)),
      );
      return on ? ref.watch(_projectMilestoneRepositoryProvider).of(key.workspaceId, key.project) : const [];
    }, name: 'projectMilestonesProvider');

/// What a person does with the milestones of a project.
final projectMilestoneActionsProvider = Provider<ProjectMilestoneActions>(
  (ref) => ProjectMilestoneActions(ref.watch(_projectMilestoneRepositoryProvider)),
);
