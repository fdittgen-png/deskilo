// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects of a workspace through `project_work_v1`: the book read, the
// editor's records filed, an entry billed, removed or its sales draft opened.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal, JsonReader;

import '../../../core/data/enum_wire.dart';
import '../../../core/data/retry.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_dates.dart';
import '../domain/project_draft.dart';
import 'project_command.dart';

const _context = 'project_work_v1';

/// Reads and changes the projects of one workspace through [_run].
class ProjectRepository {
  const ProjectRepository(this._run);

  final ProjectCommand _run;

  /// Sends the write [op], and once more at once when the connection dropped before an answer came: the server knows a
  /// request it has carried out by its id and does it only once.
  Future<ProjectRow> _send(String workspace, String op, ProjectRow data) => retryTransient(
    'project $op',
    () => _run(workspace, op, data),
    // the shortest delay its jitter can halve
    delays: const [Duration(milliseconds: 1)],
  );

  /// Every project and every entry the person may see.
  Future<ProjectBook> book(String workspace) async {
    final r = JsonReader.of(
      await _run(workspace, 'list', {}),
      context: _context,
    );
    return ProjectBook(
      projects: r.objects('projects', _project),
      entries: r.objects('entries', _entry),
    );
  }

  /// Files a new project.
  Future<void> create(String workspace, ProjectDraft d) =>
      _send(workspace, 'create', _projectRow(d));

  /// Files the change of the project with the draft's id, made on the revision [expected]; null for a server that counts
  /// none. The server refuses it when the project is at another one, and answers the revision it made; the very same
  /// change sent again is answered with that revision too.
  Future<int?> update(String workspace, ProjectDraft d, {int? expected}) async {
    final answer = await _run(workspace, 'update', {..._projectRow(d), 'expected_revision': ?expected});
    return JsonReader.of(answer, context: _context).intOrNull('revision');
  }

  /// [d] as the server takes it: the whole project, and of its later facts only the ones the draft sends.
  static ProjectRow _projectRow(ProjectDraft d) => {
        'id': d.id,
        'title': d.title,
        'category': d.category,
        'category_id': d.categoryId,
        'customer': d.customer,
        'starts': projectDay(d.starts),
        'ends': d.ends == null ? null : projectDay(d.ends!),
        'hours': d.hours,
        'budget': d.budget,
        for (final fact in ProjectFact.values)
          if (d.sent.contains(fact)) fact.wire: d.fact(fact),
      };

  /// Files a new entry, or ([converting]) turns the scheduled event with the
  /// draft's id into the draft's time.
  Future<void> add(
    String workspace,
    ProjectEntryDraft d, {
    required bool converting,
  }) => _send(workspace, converting ? 'convert' : 'add', {
    'id': d.id,
    'kind': d.kind.wire,
    'project': d.project,
    'label': d.label,
    'day': projectDay(d.day),
    'at_time': d.atTime?.toUtc().toIso8601String(),
    'minutes': d.minutes,
    'supplier': d.supplier,
    'sell': d.sell,
    'cost_net': d.costNet,
  });

  /// Makes the sales draft (and the supplier bill) of [entry].
  Future<void> bill(String workspace, ProjectEntry entry) =>
      _send(workspace, 'bill', _key(entry));

  /// Removes the entry [id] of [project], which no document was made from yet.
  Future<void> remove(String workspace, {required String id, required String? project}) =>
      _send(workspace, 'remove', {'id': id, 'project': project});

  /// The sales draft made from [entry]: the invoice it was issued as, or
  /// the draft itself for the invoice editor.
  Future<ProjectDraftOpening> draft(
    String workspace,
    ProjectEntry entry,
  ) async {
    final row = await _run(workspace, 'draft', _key(entry));
    return (
      issued: JsonReader.of(row, context: _context).stringOrNull('issued'),
      draft: row,
    );
  }

  /// Makes one sales draft of the open time and sales of [project] (each a line, named after the project) and
  /// answers it, for the invoice editor. The same [requestId] again answers the draft it made.
  Future<ProjectDraftOpening> invoice(String workspace, String project, {required String requestId}) async {
    final row = await _send(workspace, 'invoice', {'project': project, 'request_id': requestId});
    return (issued: JsonReader.of(row, context: _context).stringOrNull('issued'), draft: row);
  }

  static ProjectRow _key(ProjectEntry e) => {'id': e.id, 'project': e.project};

  /// The amount under [key], exactly; null when there is none.
  static ExactDecimal? _amount(JsonReader r, String key) => switch (r.numOrNull(key)) {
    final n? => projectAmount(n),
    null => null,
  };

  /// One project as the door answers it. A server that does not know its later facts answers no revision either.
  static Project _project(JsonReader r) => Project(
    id: r.string('id'),
    title: r.string('title'),
    category: r.stringOr('category'),
    categoryId: r.stringOrNull('category_id'),
    customer: r.stringOrNull('customer'),
    starts: r.string('starts'),
    ends: r.stringOrNull('ends'),
    hours: r.numOrNull('hours'),
    budget: _amount(r, 'budget'),
    lead: r.stringOrNull(ProjectFact.lead.wire),
    supply: ProjectSupply.of(r.stringOrNull(ProjectFact.supply.wire)),
    vatRateId: r.stringOrNull(ProjectFact.vatRate.wire),
    costBudget: _amount(r, ProjectFact.costBudget.wire),
    revision: r.intOrNull('revision'),
  );

  /// One entry as the door answers it. A kind this app does not know keeps the name the server gives it.
  static ProjectEntry _entry(JsonReader r) {
    final wire = r.string('kind');
    return ProjectEntry(
      id: r.string('id'),
      project: r.string('project'),
      kind: enumOr(ProjectKind.added, wire.toLowerCase(), ProjectKind.unknown, area: 'projects'),
      kindName: wire,
      label: r.stringOr('label'),
      day: r.string('day'),
      minutes: r.intOrNull('minutes') ?? 0,
      atTime: r.dateTimeOrNull('at_time'),
      supplier: r.stringOrNull('supplier'),
      sell: _amount(r, 'sell'),
      cost: _amount(r, 'cost'),
      costNet: _amount(r, 'cost_net'),
      invoice: r.stringOrNull('invoice'),
      bill: r.stringOrNull('bill'),
      recordedBy: r.stringOrNull('created_by_user'),
    );
  }
}
