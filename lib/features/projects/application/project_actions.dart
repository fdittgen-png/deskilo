// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with the projects of a workspace: file or change a
// project, file an entry, turn an event into time, bill an entry, remove it, open its draft, invoice the project.
// Each is the server's decision; a refusal is thrown to the caller.
import '../data/project_repository.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';

/// The projects' acts in one workspace, over [_repository].
class ProjectActions {
  const ProjectActions(this._repository);

  final ProjectRepository _repository;

  /// Files [draft] as a new project.
  Future<void> create(String workspace, ProjectDraft draft) =>
      _repository.create(workspace, draft);

  /// Files what [draft] changes of [opened], the project its form opened on. The project is read once more first, so a
  /// field the person left alone is filed as it stands now, not as it stood when the form opened. When it cannot be
  /// read, nothing is filed and the failure is the caller's to say.
  Future<void> update(String workspace, ProjectDraft draft, {required Project opened}) async {
    final now = (await _repository.book(workspace)).project(opened.id) ?? opened;
    await _repository.update(workspace, draft.changedOn(opened: opened, now: now));
  }

  /// Files [draft] as a new entry, or ([converting]) as the time the
  /// scheduled event with its id becomes.
  Future<void> add(
    String workspace,
    ProjectEntryDraft draft, {
    required bool converting,
  }) => _repository.add(workspace, draft, converting: converting);

  /// Makes the draft documents of [entry].
  Future<void> bill(String workspace, ProjectEntry entry) =>
      _repository.bill(workspace, entry);

  /// Removes [entry], which no document was made from yet.
  Future<void> remove(String workspace, ProjectEntry entry) =>
      _repository.remove(workspace, entry);

  /// One sales draft of the open time and sales of [project], to review in the invoice editor.
  Future<ProjectDraftOpening> invoice(String workspace, String project) =>
      _repository.invoice(workspace, project);

  /// The sales draft of [entry], or the invoice it was issued as.
  Future<ProjectDraftOpening> draft(String workspace, ProjectEntry entry) =>
      _repository.draft(workspace, entry);
}
