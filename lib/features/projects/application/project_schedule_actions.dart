// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with the plan of a project: one task put, linked or taken out at a time, each answered with what takes
// it back.
import '../../../core/trace/guarded.dart';
import '../data/project_schedule_repository.dart';
import '../domain/project_schedule.dart';

/// Changes the schedules of projects through [_repository], with the refusals in words.
class ProjectScheduleActions {
  const ProjectScheduleActions(this._repository);

  final ProjectScheduleRepository _repository;

  /// Files [change] in the plan of [project]. Answers what takes it back, or why it was refused in the words of [words].
  Future<({ScheduleChange? back, String? refused})> file(
    String workspace,
    String project,
    ScheduleChange change, {
    required String Function(Object error) words,
  }) async {
    ScheduleChange? back;
    final refused = await guardSave(
      domain: 'projects',
      message: 'project schedule save failed',
      action: () async => back = await _repository.file(workspace, project, change),
      problem: words,
    );
    return (back: back, refused: refused);
  }
}
