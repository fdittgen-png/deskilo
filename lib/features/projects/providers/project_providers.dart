// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart';
import '../application/project_actions.dart';
import '../data/project_command.dart';
import '../data/project_repository.dart';
import '../domain/project.dart';
import '../domain/project_overview.dart';

export '../data/project_command.dart' show ProjectCommand, ProjectRow;

/// The projects door of the selected workspace's server; the Demo answers it
/// from memory.
final projectCommandProvider = Provider<ProjectCommand>((ref) {
  final client = ref.watch(selectedWorkspaceClientProvider);
  return (w, op, data) async => await client.rpc<ProjectRow>(
    'project_work_v1',
    params: {'w': w, 'op': op, 'data': data},
  );
});

final _projectRepositoryProvider = Provider<ProjectRepository>(
  (ref) => ProjectRepository(ref.watch(projectCommandProvider)),
);

/// The projects and entries of one workspace.
final projectBookProvider = FutureProvider.autoDispose
    .family<ProjectBook, String>(
      (ref, workspace) => ref.watch(_projectRepositoryProvider).book(workspace),
      name: 'projectBookProvider',
    );

/// Where one project stands: a read of its own, so that its figures can fail and be asked for again beside the names and
/// the entries.
final projectOverviewProvider = FutureProvider.autoDispose.family<ProjectOverview, ({String workspaceId, String project})>(
  (ref, key) => ref.watch(_projectRepositoryProvider).overview(key.workspaceId, key.project),
  name: 'projectOverviewProvider',
);

/// What a person does with the projects.
final projectActionsProvider = Provider<ProjectActions>(
  (ref) => ProjectActions(ref.watch(_projectRepositoryProvider)),
);
