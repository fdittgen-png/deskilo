// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The milestones of a project: read through the projects' door, changed through one of their own,
// `project_milestone_v1(w, op, data)`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/data/retry.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_milestone.dart';
import 'project_command.dart';

const _context = 'project_milestone_v1';

/// What a person does with a milestone that stands, beside changing its values.
enum ProjectMilestoneAct { achieve, accept, reopen, archive, restore, remove }

/// Reads the milestones of one workspace through [_work] and changes them through [_run].
class ProjectMilestoneRepository {
  const ProjectMilestoneRepository(this._work, this._run);

  final ProjectCommand _work, _run;

  /// Sends the change [op], and once more at once when the connection dropped before an answer came: the server does the
  /// same request only once.
  Future<ProjectRow> _send(ProjectCommand door, String workspace, String op, ProjectRow data) => retryTransient(
    'milestone $op',
    () => door(workspace, op, data),
    // the shortest delay its jitter can halve
    delays: const [Duration(milliseconds: 1)],
  );

  /// The milestones of [project], the first due first, the archived ones too.
  Future<List<ProjectMilestone>> of(String workspace, String project) async {
    final r = JsonReader.of(await _work(workspace, 'milestones', {'project': project}), context: _context);
    return r.objects('milestones', _milestone);
  }

  /// Files [draft], and answers how many open hours its new price holds from now on; null where it changes none.
  Future<int?> save(String workspace, ProjectMilestoneDraft draft) async {
    final answer = await _send(_run, workspace, 'save', {
      'id': draft.id,
      'project': draft.project,
      'title': draft.title,
      'due': draft.due,
      'weight': draft.weight,
      'amount': draft.amount,
      'needs_acceptance': draft.needsAcceptance,
      'expected_revision': ?draft.revision,
    });
    return JsonReader.of(answer, context: _context).intOrNull('not_billable');
  }

  /// Does [act] with [milestone] as it was read. The [day] is that of achieving or accepting; who accepted it, and the
  /// reference, go with the acceptance.
  Future<void> change(
    String workspace,
    ProjectMilestoneAct act,
    ProjectMilestone milestone, {
    String? day,
    String? acceptedBy,
    String? reference,
  }) => _send(_run, workspace, act.name, {
    'id': milestone.id,
    'expected_revision': milestone.revision,
    'day': ?day,
    'accepted_by': ?acceptedBy,
    'accepted_reference': ?reference,
  });

  /// Puts [entry] under the milestone with the id [milestone], or under none. Under a priced one an hour is invoiced beside
  /// the price only as an [extra].
  Future<void> put(String workspace, ProjectEntry entry, String? milestone, {bool? extra}) => _send(
    _work,
    workspace,
    'set_milestone',
    {'id': entry.id, 'project': entry.project, 'milestone': milestone, 'extra': ?extra},
  );

  /// One milestone as the door answers it: a fact it does not have has no key.
  static ProjectMilestone _milestone(JsonReader r) => ProjectMilestone(
    id: r.string('id'),
    title: r.string('title'),
    weight: r.integer('weight'),
    state: ProjectMilestoneState.of(r.stringOrNull('state')),
    revision: r.integer('revision'),
    due: r.stringOrNull('due'),
    amount: switch (r.numOrNull('amount')) {
      final n? => projectAmount(n),
      null => null,
    },
    needsAcceptance: r.raw('needs_acceptance') == true,
    achievedOn: r.stringOrNull('achieved_on'),
    acceptedOn: r.stringOrNull('accepted_on'),
    acceptedBy: r.stringOrNull('accepted_by'),
    acceptedReference: r.stringOrNull('accepted_reference'),
    archivedOn: r.stringOrNull('archived_on'),
    line: switch (r.objectOrNull('line')) {
      final line? => (
        id: line.string('id'),
        state: ProjectEntryState.of(line.stringOrNull('state')),
        draft: line.stringOrNull('draft'),
      ),
      null => null,
    },
  );
}

/// A milestone on its day as the calendar and the schedule are told it.
ProjectMilestoneDay projectMilestoneDayOf(JsonReader r) => (
  id: r.string('id'),
  project: r.stringOrNull('project'),
  title: r.string('title'),
  due: r.stringOrNull('due'),
  state: ProjectMilestoneState.of(r.stringOrNull('state')),
);
