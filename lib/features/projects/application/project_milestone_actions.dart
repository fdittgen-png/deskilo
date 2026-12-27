// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with the milestones of a project, between the pages and the server's doors.
import '../data/project_milestone_repository.dart';
import '../domain/project.dart';
import '../domain/project_milestone.dart';
import '../domain/project_milestone_pick.dart';

/// Reads and changes the milestones of a project for its pages.
class ProjectMilestoneActions {
  const ProjectMilestoneActions(this._milestones);

  final ProjectMilestoneRepository _milestones;

  /// The milestones of [project] as they stand now.
  Future<List<ProjectMilestone>> of(String workspace, String project) => _milestones.of(workspace, project);

  /// Files [draft]; answers how many open hours its new price includes from now on, null where the server says none.
  Future<int?> save(String workspace, ProjectMilestoneDraft draft) => _milestones.save(workspace, draft);

  /// Does [act] with [milestone], on [day] where it was achieved or accepted, [acceptedBy] whom and under which [reference].
  Future<void> change(
    String workspace,
    ProjectMilestoneAct act,
    ProjectMilestone milestone, {
    String? day,
    String? acceptedBy,
    String? reference,
  }) => _milestones.change(workspace, act, milestone, day: day, acceptedBy: acceptedBy, reference: reference);

  /// Puts [entry] under the milestone of [pick], or under none; only of an hour is it asked whether it is an extra.
  Future<void> put(String workspace, ProjectEntry entry, ProjectMilestonePick pick) =>
      _milestones.put(workspace, entry, pick.id, extra: entry.kind == ProjectKind.time ? pick.extra : null);
}
