// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects of a workspace through `project_work_v1`: the book read in
// parts, the editor's records filed, an entry billed, removed or its sales draft opened.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal, JsonReader;

import '../../../core/data/enum_wire.dart';
import '../../../core/data/retry.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_dates.dart';
import '../domain/project_document.dart';
import '../domain/project_draft.dart';
import '../domain/project_milestone_day.dart';
import '../domain/project_overview.dart';
import 'project_booking_row.dart';
import 'project_command.dart';
import 'project_milestone_repository.dart' show projectMilestoneDayOf;

const _context = 'project_work_v1';

/// How often a project's entries are read when they change while they are read.
const _reads = 3;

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

  /// The projects of the workspace, without their entries.
  Future<ProjectBook> projects(String workspace) async {
    final r = JsonReader.of(await _run(workspace, 'projects', const {}), context: _context);
    return ProjectBook(projects: r.objects('projects', _project));
  }

  /// The entries of [project], those that wait for a decision apart, and what suppliers asked last.
  Future<ProjectBook> work(String workspace, String project) => _whole(workspace, 'entries', {'project': project});

  /// The entries of all projects with an hour from [from] on and before [to].
  Future<ProjectBook> dated(String workspace, DateTime from, DateTime to) =>
      // a server of before does not know the last word, and leaves the events without an hour out
      _whole(workspace, 'dated', {
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        'whole_days': true,
      });

  /// All entries the question [op] with [data] has: the server answers them in parts, and says with each how many there are.
  /// An entry that moved while the parts were read stands once, as it was told last. When the number says that one is
  /// missing, everything is read again; the last of [_reads] stands as it is.
  Future<ProjectBook> _whole(String workspace, String op, ProjectRow data) async {
    for (var read = 1; ; read++) {
      final told = <String, ({bool? review, ProjectEntry entry})>{};
      var costs = const <String, ExactDecimal>{};
      var milestones = const <ProjectMilestoneDay>[];
      ProjectRow? after;
      int? total;
      do {
        final r = JsonReader.of(await _run(workspace, op, {...data, 'after': ?after}), context: _context);
        for (final e in r.objects('entries', (e) => (review: _reviewOf(e), entry: _entry(e)))) {
          told
            ..remove(e.entry.id)
            ..[e.entry.id] = e;
        }
        if (r.objectOrNull('last_costs') case final asked?) {
          costs = {for (final supplier in asked.json.keys) supplier: ?_amount(asked, supplier)};
        }
        // they come with the first part; a server of before, and one whose function is off, sends none
        if (r.raw('milestones') != null) milestones = r.objects('milestones', projectMilestoneDayOf);
        after = r.objectOrNull('next')?.json;
        total = r.intOrNull('total');
      } while (after != null);
      if (total != null && total != told.length && read < _reads) continue;
      return ProjectBook(
        entries: [for (final e in told.values) if (e.review == null) e.entry],
        waiting: [for (final e in told.values) if (e.review case final returned?) (entry: e.entry, returned: returned)],
        lastCosts: costs,
        milestones: milestones,
      );
    }
  }

  /// Where [project] stands: its hours, its sales by how far they are, what is unpaid, and its costs for who may see them.
  Future<ProjectOverview> overview(String workspace, String project) async =>
      _overview(JsonReader.of(await _run(workspace, 'overview', {'project': project}), context: _context));

  /// The orders, invoices, credit notes, purchase orders and bills of [project].
  Future<ProjectDocuments> documents(String workspace, String project) async {
    final r = JsonReader.of(await _run(workspace, 'documents', {'project': project}), context: _context);
    return ProjectDocuments(listed: r.objects('documents', _document), rest: r.intOrNull('rest') ?? 0);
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
    'sell': d.billable ? d.sell : null,
    // said only where it is so: a server of before knows no such price
    if (d.billable && d.sell != null && d.sellGross) 'sell_gross': true,
    // said only where it is not: a server of before takes the rest as it always did
    if (!d.billable) 'billable': false,
    'cost_net': d.costNet,
    // a key that is not there leaves it to the server who does it; null says nobody
    if (d.doer case final doer?) 'worker': doer.member,
    // a server of before knows none of these: a sale without them is filed as it always was
    'quantity': ?d.quantity,
    'unit': ?d.unit,
    'item': ?d.item,
    'variant': ?d.variant,
    'place': ?d.place,
    if (d.milestone case final pick?) ...{'milestone': pick.id, if (pick.extra && d.billable) 'extra': true},
  });

  /// Files the booking [reservation] of a place as an event of [project] called [label], under the new entry id [id]. Its
  /// day, its hour and its length are the booking's; a booking the project has already makes no second event.
  Future<void> addBooked(
    String workspace, {
    required String id,
    required String project,
    required String reservation,
    required String label,
  }) => _send(workspace, 'add', {
    'id': id,
    'kind': ProjectKind.event.wire,
    'project': project,
    'label': label,
    'reservation': reservation,
  });

  /// Makes the sales draft (and the supplier bill) of [entry].
  Future<void> bill(String workspace, ProjectEntry entry) =>
      _send(workspace, 'bill', _key(entry));

  /// Gives the event [entry] to [member], or to nobody (null). The server refuses it when somebody else does the event now
  /// than [entry] says.
  Future<void> assign(String workspace, ProjectEntry entry, String? member) =>
      _send(workspace, 'assign', {..._key(entry), 'worker': member, 'expected_worker': entry.worker});

  /// Says that the event [entry] was done today, by the business's calendar. One that is done already keeps its day.
  Future<void> done(String workspace, ProjectEntry entry) => _send(workspace, 'done', _key(entry));

  /// Opens the event [entry] again after it was done.
  Future<void> reopen(String workspace, ProjectEntry entry) => _send(workspace, 'reopen', _key(entry));

  /// Says what an hour of the member [entry] puts on the team is invoiced at from now on, as decimal text; null for no rate.
  Future<void> rate(String workspace, ProjectEntry entry, String? sell) =>
      _send(workspace, 'rate', {..._key(entry), 'sell': sell});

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
      bills: const <String>[],
    );
  }

  /// Makes one sales draft of the time and sales [entries] of [project] (each a line, named after the project) and
  /// answers it, for the invoice editor, with the bills their suppliers' work went on. Without [entries] it holds what is
  /// ready; with [bills] false no bill is made. The same [requestId] again answers the draft it made.
  Future<ProjectDraftOpening> invoice(
    String workspace,
    String project, {
    required String requestId,
    List<String>? entries,
    bool? bills,
  }) async {
    final row = await _send(workspace, 'invoice', {
      'project': project,
      'request_id': requestId,
      'entries': ?entries,
      'bills': ?bills,
    });
    final r = JsonReader.of(row, context: _context);
    return (issued: r.stringOrNull('issued'), draft: row, bills: r.strings('bills'));
  }

  /// Says that the time or the sale [entry] is [billable], or that nobody is billed for it. The server refuses it once the
  /// entry is on a draft. Time without a price needs [sell], as decimal text, to become billable; with [sellGross] that price
  /// has the VAT in it.
  Future<void> setBillable(
    String workspace,
    ProjectEntry entry, {
    required bool billable,
    String? sell,
    bool sellGross = false,
  }) => _send(workspace, 'set_billable', {
    ..._key(entry),
    'billable': billable,
    'sell': ?sell,
    if (sell != null && sellGross) 'sell_gross': true,
  });

  /// Closes [project] today, by the business's calendar. The server refuses it while work is still to be invoiced.
  Future<void> close(String workspace, String project) => _send(workspace, 'close_project', {'project': project});

  /// Opens the closed [project] again.
  Future<void> reopenProject(String workspace, String project) =>
      _send(workspace, 'reopen_project', {'project': project});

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
    placeCountry: r.stringOrNull(ProjectFact.placeCountry.wire),
    placeVatReviewed: r.json[ProjectFact.placeVatReviewed.wire] == true,
    // named on every project, as empty where there is none
    knowsPlace: r.json.containsKey(ProjectFact.placeCountry.wire),
    closedOn: r.stringOrNull('closed_on'),
    // the server names the day of an open project too, as empty
    knowsClosing: r.json.containsKey('closed_on'),
  );

  /// The figures as the door answers them. A figure every server gives has to be there: without it the read fails, so that
  /// nobody takes what is not known for a zero.
  static ProjectOverview _overview(JsonReader r) {
    final sales = JsonReader.of(r.raw('sales'), context: '$_context.sales');
    return ProjectOverview(
      hoursPlanned: r.numOrNull('hours_planned'),
      minutesPosted: r.integer('minutes_posted'),
      sales: ProjectSales(
        planned: sales.integer('planned'),
        ready: sales.integer('ready'),
        inReview: sales.integer('in_review'),
        invoiced: sales.integer('invoiced'),
        paid: sales.integer('paid'),
      ),
      salesBudget: r.intOrNull('sales_budget'),
      budgetState: ProjectBudgetState.of(r.stringOrNull('budget_state')),
      unpaid: r.integer('unpaid'),
      onVoidInvoice: r.intOrNull('on_void_invoice') ?? 0,
      next: switch (r.objectOrNull('next')) {
        final e? => ProjectNextEvent(
          id: e.string('id'),
          label: e.stringOr('label'),
          day: e.string('day'),
          atTime: e.dateTimeOrNull('at_time'),
          minutes: e.intOrNull('minutes') ?? 0,
          worker: e.stringOrNull('worker'),
        ),
        null => null,
      },
      // the server names a cost only to a person who manages purchases
      costs: r.raw('cost') == null
          ? null
          : ProjectCosts(
              cost: r.integer('cost'),
              withVat: r.integer('costs_with_vat'),
              budget: r.intOrNull('cost_budget'),
              margin: r.intOrNull('margin'),
              budgetState: ProjectBudgetState.of(r.stringOrNull('cost_state')),
            ),
      orders: switch (r.objectOrNull('orders')) {
        final o? => ProjectOrders(ordered: o.integer('ordered'), invoiced: o.integer('invoiced')),
        null => null,
      },
      inOtherCurrency: r.intOrNull('in_other_currency') ?? 0,
      percent: r.intOrNull('percent'),
      nextMilestone: switch (r.objectOrNull('next_milestone')) {
        final m? => (id: m.string('id'), title: m.string('title'), due: m.stringOrNull('due')),
        null => null,
      },
    );
  }

  /// One document as the door answers it.
  static ProjectDocument _document(JsonReader r) {
    final wire = r.string('kind');
    return ProjectDocument(
      kind: ProjectDocumentKind.of(wire),
      kindWire: wire,
      id: r.string('id'),
      number: r.stringOrNull('number'),
      day: r.string('day'),
      netMinor: r.intOrNull('net'),
      currency: r.string('currency'),
      state: r.stringOrNull('state'),
    );
  }

  /// Whether the time of a member was returned (true) or waits (false); null for an entry that counts.
  static bool? _reviewOf(JsonReader r) => switch (r.stringOrNull('state')) {
    'awaiting' => false,
    'returned' => true,
    _ => null,
  };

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
      place: r.stringOrNull('place'),
      supplier: r.stringOrNull('supplier'),
      sell: _amount(r, 'sell'),
      sellGross: r.json['sell_gross'] == true,
      sellNet: r.intOrNull('sell_net'),
      cost: _amount(r, 'cost'),
      costNet: _amount(r, 'cost_net'),
      invoice: r.stringOrNull('invoice'),
      bill: r.stringOrNull('bill'),
      recordedBy: r.stringOrNull('created_by_user'),
      // a server of before sends no such key; one that knows says null for nobody
      doer: r.json.containsKey('worker') ? (member: r.stringOrNull('worker')) : null,
      doneOn: r.stringOrNull('done_on'),
      state: _reviewOf(r) == null ? ProjectEntryState.of(r.stringOrNull('state')) : null,
      quantity: _amount(r, 'quantity'),
      unit: r.stringOrNull('unit'),
      item: r.stringOrNull('item'),
      variant: r.stringOrNull('variant'),
      booking: projectBookingOf(r),
      milestone: r.stringOrNull('milestone'),
    );
  }
}
