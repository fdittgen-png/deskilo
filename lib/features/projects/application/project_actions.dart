// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with the projects of a workspace: file or change a
// project, file an entry, turn an event into time, say who does an event and
// that it is done, bill an entry, say that it is not billable, remove it,
// open its draft, invoice the project, close it. Each is the server's decision; a refusal is thrown to the caller.
import '../../../core/ids/request_id.dart';
import '../../../core/text/text_limits.dart';
import '../data/project_repository.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';
import 'project_change.dart';
import 'project_filing.dart';
import 'project_refusal.dart';

/// The projects' acts in one workspace, over [_repository].
class ProjectActions {
  const ProjectActions(this._repository);

  final ProjectRepository _repository;

  /// Files [draft] as a new project; [filing] knows what earlier presses of Save came to.
  Future<void> create(String workspace, ProjectDraft draft, ProjectFiling filing) =>
      filing.project(_repository, workspace, draft);

  /// Files what [draft] changes of the project [change] is about; [change] knows what earlier presses of Save came to.
  /// Empty once it is filed; else nothing was, and these are the parts somebody else changed too.
  Future<Set<ProjectPart>> update(String workspace, ProjectDraft draft, ProjectChange change) =>
      change.file(_repository, workspace, draft);

  /// Files [draft] as a new entry; [filing] knows what earlier presses of Save came to.
  Future<void> add(String workspace, ProjectEntryDraft draft, ProjectFiling filing) =>
      filing.entry(_repository, workspace, draft);

  /// Files [draft] as the time the scheduled event with its id becomes.
  Future<void> convert(String workspace, ProjectEntryDraft draft) =>
      _repository.add(workspace, draft, converting: true);

  /// Files the standing booking [reservation] of the place [place] as an event of [project]. Asked twice it makes one event:
  /// the server knows the booking on its project.
  Future<void> addBooked(
    String workspace, {
    required String project,
    required String reservation,
    required String place,
  }) => _repository.addBooked(
    workspace,
    id: newRequestId(),
    project: project,
    reservation: reservation,
    label: place.length > TextLimits.projectTimeWords ? place.substring(0, TextLimits.projectTimeWords) : place,
  );

  /// Makes the draft documents of [entry].
  Future<void> bill(String workspace, ProjectEntry entry) =>
      _repository.bill(workspace, entry);

  /// Gives the event [entry] to [member], or to nobody (null), as long as the one [entry] names still does it.
  Future<void> assign(String workspace, ProjectEntry entry, String? member) =>
      _repository.assign(workspace, entry, member);

  /// Says that the event [entry] was done today.
  Future<void> done(String workspace, ProjectEntry entry) => _repository.done(workspace, entry);

  /// Opens the event [entry] again.
  Future<void> reopen(String workspace, ProjectEntry entry) => _repository.reopen(workspace, entry);

  /// Says what an hour of the member [entry] puts on the team is invoiced at; null takes the rate away.
  Future<void> rate(String workspace, ProjectEntry entry, String? sell) => _repository.rate(workspace, entry, sell);

  /// Removes [entry], which no document was made from yet.
  Future<void> remove(String workspace, ProjectEntry entry) =>
      _repository.remove(workspace, id: entry.id, project: entry.project);

  /// One sales draft of the time and sales [entries] of [project], or of all that are ready, to review in the invoice
  /// editor; with [bills] false the bills of their suppliers are left for later. Asked again under the same [requestId]
  /// it is the same draft.
  Future<ProjectDraftOpening> invoice(
    String workspace,
    String project, {
    required String requestId,
    List<String>? entries,
    bool? bills,
  }) => _repository.invoice(workspace, project, requestId: requestId, entries: entries, bills: bills);

  /// Says whether anybody is billed for the time or the sale [entry].
  /// With [sellGross] the price [sell] it gets has the VAT in it.
  Future<void> setBillable(
    String workspace,
    ProjectEntry entry, {
    required bool billable,
    String? sell,
    bool sellGross = false,
  }) => _repository.setBillable(workspace, entry, billable: billable, sell: sell, sellGross: sellGross);

  /// Closes [project]. Null once it is closed; else nothing was changed, and this is the work that is left to invoice.
  Future<ProjectStaysOpen?> close(String workspace, String project) async {
    try {
      await _repository.close(workspace, project);
      return null;
    } on Object catch (e, st) {
      // what is left is an answer the page leads on from; anything else is a failure
      if (projectOpenWork(e) case final open?) return (work: open, milestones: projectWaitingMilestones(e));
      Error.throwWithStackTrace(e, st);
    }
  }

  /// Opens the closed [project] again.
  Future<void> reopenProject(String workspace, String project) => _repository.reopenProject(workspace, project);

  /// The sales draft of [entry], or the invoice it was issued as.
  Future<ProjectDraftOpening> draft(String workspace, ProjectEntry entry) =>
      _repository.draft(workspace, entry);
}
