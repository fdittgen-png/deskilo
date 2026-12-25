// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with the projects of a workspace: file or change a
// project, file an entry, turn an event into time, bill an entry, remove it, open its draft, invoice the project.
// Each is the server's decision; a refusal is thrown to the caller.
import '../data/project_repository.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';
import 'project_filing.dart';

/// The projects' acts in one workspace, over [_repository].
class ProjectActions {
  const ProjectActions(this._repository);

  final ProjectRepository _repository;

  /// Files [draft] as a new project; [filing] knows what earlier presses of Save came to.
  Future<void> create(String workspace, ProjectDraft draft, ProjectFiling filing) =>
      filing.project(_repository, workspace, draft);

  /// Files what [draft] changes of [opened], the project its form opened on. The project is read once more first, so a
  /// field the person left alone is filed as it stands now, not as it stood when the form opened. When it cannot be
  /// read, nothing is filed and the failure is the caller's to say.
  Future<void> update(String workspace, ProjectDraft draft, {required Project opened}) async {
    final now = (await _repository.book(workspace)).project(opened.id) ?? opened;
    await _repository.update(workspace, draft.changedOn(opened: opened, now: now));
  }

  /// Files [draft] as a new entry; [filing] knows what earlier presses of Save came to.
  Future<void> add(String workspace, ProjectEntryDraft draft, ProjectFiling filing) =>
      filing.entry(_repository, workspace, draft);

  /// Files [draft] as the time the scheduled event with its id becomes.
  Future<void> convert(String workspace, ProjectEntryDraft draft) =>
      _repository.add(workspace, draft, converting: true);

  /// Makes the draft documents of [entry].
  Future<void> bill(String workspace, ProjectEntry entry) =>
      _repository.bill(workspace, entry);

  /// Removes [entry], which no document was made from yet.
  Future<void> remove(String workspace, ProjectEntry entry) =>
      _repository.remove(workspace, id: entry.id, project: entry.project);

  /// One sales draft of the open time and sales of [project], to review in the invoice editor. Asked again under the same
  /// [requestId] it is the same draft.
  Future<ProjectDraftOpening> invoice(String workspace, String project, {required String requestId}) =>
      _repository.invoice(workspace, project, requestId: requestId);

  /// The sales draft of [entry], or the invoice it was issued as.
  Future<ProjectDraftOpening> draft(String workspace, ProjectEntry entry) =>
      _repository.draft(workspace, entry);
}
