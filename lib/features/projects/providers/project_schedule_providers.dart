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

final _repositoryProvider = Provider<ProjectScheduleRepository>(
  (ref) => ProjectScheduleRepository(ref.watch(projectScheduleCommandProvider)),
);

final projectScheduleActionsProvider = Provider<ProjectScheduleActions>(
  (ref) => ProjectScheduleActions(ref.watch(_repositoryProvider)),
);

typedef ProjectScheduleKey = ({String workspaceId, String project});

final projectScheduleProvider = FutureProvider.autoDispose.family<ProjectSchedule, ProjectScheduleKey>(
  (ref, key) => ref.watch(_repositoryProvider).read(key.workspaceId, key.project),
  name: 'projectScheduleProvider',
);
