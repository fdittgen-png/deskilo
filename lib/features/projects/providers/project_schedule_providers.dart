// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart';
import '../application/project_schedule_actions.dart';
import '../data/project_command.dart';
import '../data/project_schedule_repository.dart';
import '../domain/project_schedule.dart';

/// The schedules' door of the selected workspace's server; the Demo answers it from memory.
final projectScheduleCommandProvider = Provider<ProjectCommand>((ref) {
  final client = ref.watch(selectedWorkspaceClientProvider);
  return (w, op, data) async =>
      await client.rpc<ProjectRow>('project_schedule_v1', params: {'w': w, 'op': op, 'data': data});
});

/// The schedules of the selected workspace, read and changed through its door.
final _repositoryProvider = Provider<ProjectScheduleRepository>(
  (ref) => ProjectScheduleRepository(ref.watch(projectScheduleCommandProvider)),
);

/// What a person does with a schedule.
final projectScheduleActionsProvider = Provider<ProjectScheduleActions>(
  (ref) => ProjectScheduleActions(ref.watch(_repositoryProvider)),
);

/// Whose schedule: a project of a workspace.
typedef ProjectScheduleKey = ({String workspaceId, String project});

/// The schedule of one project, read again when one of its two tables changes.
final projectScheduleProvider = FutureProvider.autoDispose.family<ProjectSchedule, ProjectScheduleKey>(
  (ref, key) => ref.watch(_repositoryProvider).read(key.workspaceId, key.project),
  name: 'projectScheduleProvider',
);
