// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers the projects door (`project_work_v1`) from memory. The
// app layer installs it (lib/app/projects_door_wiring.dart), so this file
// names no projects type.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactDecimal, isoDay;

import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../../failure/app_failure.dart';
import '../../format/decimal_input.dart';
import '../demo_clock.dart';
import '../demo_fixture.dart';
import '../demo_persona.dart';
import '../demo_space_ids.dart';
import '../routing/demo_viewer.dart';
import '../seed/demo_freelancer_seed.dart' show demoKesslerPrinter, demoKesslerProjectId;
import '../seed/demo_member_time_seed.dart';
import 'demo_feature_gate.dart';
import 'demo_member_time.dart';
import 'demo_project_bookings.dart';
import 'demo_project_documents.dart';
import 'demo_project_invoice.dart';
import 'demo_project_kpi.dart';
import 'demo_project_milestones.dart';
import 'demo_project_overview.dart';
import 'demo_project_parts.dart';
import 'demo_project_place.dart';
import 'demo_project_sales_net.dart';
import 'demo_project_team.dart';
import 'money/demo_standalone_invoice_commands.dart';
import 'money/standalone/demo_standalone_domain.dart';
import 'purchases/demo_purchases_domain.dart';
import 'workspace_repository.dart' show FakeWorkspaceMembership;

/// One JSON object of the projects door.
typedef _Row = Map<String, Object?>;

/// The projects of one business, what was recorded on them, and the requests carried out.
typedef _Book = ({List<_Row> projects, List<_Row> entries, List<_Row> milestones, DemoProjectRequests asked});

/// The answer to a request that was carried out before.
const _Row _replayed = {'replayed': true};

/// The books of a visit, by business. They belong to the visit and not to the person it is looked at through; kept beside
/// the fixture and not in it: the fixture knows no projects.
final _booksOf = Expando<Map<String, _Book>>('demo projects');

/// The book of the business [w] among [books], opened at its first use.
_Book _bookOf(Map<String, _Book> books, String w) => books.putIfAbsent(
  w,
  () => switch (w) {
    demoFreelancerSpaceId => _kesslerBook(),
    _studio => (
      projects: [demoOpenHouse(demoSeedNow)],
      entries: demoOpenHouseEntries(demoSeedNow),
      milestones: demoOpenHouseMilestones(demoSeedNow),
      asked: {},
    ),
    _ => (projects: <_Row>[], entries: <_Row>[], milestones: <_Row>[], asked: {}),
  },
);

/// What the book keeps of an entry and no list says.
const _unsaid = {'invoice_line', 'review', 'event', 'reservation', 'made_by'};

/// The main business of the Demo, which has a team; its requests are the visit's.
const _studio = 'ws-1';

/// Lets the members' time of the [visit] follow the decisions on it.
void followDemoMemberTime(DemoFixture visit) =>
    followDemoTimeDecisions(visit.events, () => _bookOf(_booksOf[visit] ??= {}, _studio).entries);

/// The members' time of the business [w] of [visit], asked for by who looks through [viewer].
DemoMemberTime _memberTimeOf(_Book book, DemoFixture? visit, String w, DemoViewer? viewer) => DemoMemberTime(
  workspaceId: w,
  projects: book.projects,
  entries: book.entries,
  asked: book.asked,
  events: w == _studio ? visit?.events : null,
  team: _teamOf(visit, w, viewer),
  dayOf: (at) => _dayOf(visit, w, at),
  bookings: _bookingsOf(visit, w, viewer),
);

/// The bookings of the business [w] of [visit], for who looks through [viewer].
DemoProjectBookings _bookingsOf(DemoFixture? visit, String w, DemoViewer? viewer) => DemoProjectBookings(
  visit: visit,
  workspaceId: w,
  viewer: viewer,
  dayOf: (at) => _dayOf(visit, w, at),
);

/// Whether the project [id] of the business [w] of [visit] is closed; null for a project the business does not have.
bool? demoProjectClosed(DemoFixture visit, String w, String id) {
  final row = _bookOf(_booksOf[visit] ??= {}, w).projects.where((p) => p['id'] == id).firstOrNull;
  return row == null ? null : row['closed_on'] != null;
}

/// What the first goal "time" asks of the projects of the business [w] of [visit] on the day [today]: whether there is
/// one, one that is open and has begun, and whether time was recorded.
({bool project, bool open, bool timed}) demoProjectTime(DemoFixture visit, String w, String today) {
  final book = _bookOf(_booksOf[visit] ??= {}, w);
  return (
    project: book.projects.isNotEmpty,
    open: book.projects.any((p) => p['closed_on'] == null && '${p['starts']}'.compareTo(today) <= 0),
    timed: book.entries.any((e) => e['kind'] == 'Time'),
  );
}

/// What stands before a question to the projects door that belongs to the milestones' own door, or to the schedule: both
/// share the book of the projects.
const _milestonesDoor = 'project_milestone_v1 ', _marks = 'marks';

/// The milestones' door of the Demo, over the [projects] door, which holds the book.
Future<Map<String, Object?>> Function(String w, String op, Map<String, Object?> data) demoProjectMilestoneDoor(
  Future<Map<String, Object?>> Function(String w, String op, Map<String, Object?> data) projects,
) => (w, op, data) => projects(w, '$_milestonesDoor$op', data);

/// The milestones the schedule of [project] marks, asked of the [projects] door; null while the function is off.
Future<Object?> demoProjectMarks(
  Future<Map<String, Object?>> Function(String w, String op, Map<String, Object?> data) projects,
  String w,
  Object? project,
) async => (await projects(w, '$_milestonesDoor$_marks', {'project': project}))['milestones'];

/// The milestones of the [book] of the business [w] of [visit], whose lines are as far as the drafts of [sales].
DemoProjectMilestones _milestonesOf(
  _Book book,
  DemoFixture? visit,
  String w,
  StandaloneInvoiceCommands Function() sales,
) => DemoProjectMilestones(
  projects: book.projects,
  entries: book.entries,
  rows: book.milestones,
  asked: book.asked,
  business: (
    on: visit == null || demoMilestonesOn(visit.workspaces, w),
    today: _todayOf(visit, w),
    decimals: _decimalsOf(visit, w),
    stateOf: (e) => demoProjectEntryState(e, sales),
  ),
);

/// The Demo's projects door, in memory for the [visit], whichever person looks; without one, for this door alone. Its
/// drafts go through Money's own [sales] and [purchases], as the server's do. [vatPercent] is the business's own rate,
/// which the bill of a cost before VAT states. Only a [viewer] who manages purchases sees and changes a cost budget;
/// without one, whoever asks may. [records] answers the orders and bills a business keeps beside its projects; without it
/// there are none.
Future<Map<String, Object?>> Function(String, String, Map<String, Object?>)
demoProjects(
  StandaloneInvoiceCommands Function() sales,
  PurchaseRepository Function() purchases, {
  double Function()? vatPercent,
  DemoFixture? visit,
  DemoViewer? viewer,
  Future<DemoProjectRecords> Function(String workspace)? records,
}) {
  final books = visit == null ? <String, _Book>{} : _booksOf[visit] ??= {};
  return (w, op, data) async {
    final buys = viewer?.managesPurchases ?? true;
    final book = _bookOf(books, w);
    if (demoAsksAsMember(op, data, viewer)) return _memberTimeOf(book, visit, w, viewer).run(op, data, viewer);
    final milestones = _milestonesOf(book, visit, w, sales);
    if (milestones.answer(op, data, prefix: _milestonesDoor, marks: _marks) case final answer?) return answer;
    if (op == 'list' || demoProjectParts.contains(op)) {
      final bookings = _bookingsOf(visit, w, viewer);
      final part = _read(book, sales, op, data, bookings, (
        buys: buys,
        zone: visit?.workspaces.target(w)?.timezone,
        netOf: (e) => _netOf(book, visit, w, e, sales),
      ));
      return {...part, ...milestones.beside(op, data, (at) => _dayOf(visit, w, at))};
    }
    if (op == demoProjectFigureOps.hours || op == demoProjectFigureOps.margin) {
      final beside = (sales: sales, records: await records?.call(w) ?? demoNoProjectRecords);
      return _overAll(book, visit, w, op, data, beside);
    }
    if (op == 'overview' || op == 'documents') {
      final kept = _booksOn(book, visit, w, data['project'], sales, await records?.call(w) ?? demoNoProjectRecords);
      if (op == 'documents') return kept.documents();
      return {..._overview(kept, visit, w, buys: buys), ...milestones.figures(data['project'])};
    }
    _checkAsked(op, data, buys: buys);
    final fresh = _fresh(book, op, data, _bookingsOf(visit, w, viewer));
    if (fresh == null) return _replayed;
    data = fresh;
    if (const {'create', 'update', 'add', 'convert', 'rate', 'set_billable'}.contains(op)) {
      _checkDecimals(data, _decimalsOf(visit, w));
    }
    if (op == 'create' || op == 'update') _checkFacts(visit, w, _projectOf(book, data), data);
    if (op == 'create') return _create(book, data);
    if (op == 'update') return _change(book, data);
    final documents = (
      sales: sales,
      purchases: purchases,
      vatPercent: vatPercent?.call() ?? 0,
      buys: buys,
      currency: _currencyOf(visit, w),
    );
    return _onProject(book, w, op, data, documents, (team: _teamOf(visit, w, viewer), milestones: milestones));
  };
}

/// Refuses a change that names no record, or costs to a person who may not see them ([buys] is false).
void _checkAsked(String op, _Row data, {required bool buys}) {
  if (!buys) _checkNoCosts(op, data);
  if (const {'create', 'add', 'convert', 'remove'}.contains(op) && data['id'] == null) {
    throw demoProjectRefused('id', 'missing');
  }
}

/// Adds the project [data] to [book].
_Row _create(_Book book, _Row data) {
  book.projects.add({..._noFacts, ..._kept(data), 'revision': 1});
  _keep(book, 'create', data);
  return {};
}

/// What [data] asks of [book] with [op], an entry of a booking with the times [bookings] know; null when it was asked before.
_Row? _fresh(_Book book, String op, _Row data, DemoProjectBookings bookings) {
  final booked = op == 'add' && data['reservation'] != null;
  if ((booked || op == 'create') && _asked(book, op, data)) return null;
  if (!booked) return data;
  final times = bookings.timesOf(data);
  // a booking stands on a project once: asked again under any id, no second event is made of it
  if (demoBookedOn(book.entries, data)) return null;
  return {...data, ...times, 'worker': times['member']}..remove('member');
}

/// The people of the business [w] of [visit], asked for by who looks through [viewer]. Without a visit nobody is known
/// to have left.
DemoProjectTeam _teamOf(DemoFixture? visit, String w, DemoViewer? viewer) {
  final me = viewer?.memberId;
  final tablet = me != null && (visit?.workspaces.memberOf(me)?.isKiosk ?? false);
  return DemoProjectTeam(
    isActive: (id) => visit?.workspaces.isActivePerson(id) ?? true,
    me: tablet ? null : me,
    today: _todayOf(visit, w),
  );
}

/// The day it is in the business [w] of [visit], `yyyy-mm-dd`.
String _todayOf(DemoFixture? visit, String w) => _dayOf(visit, w, demoSeedNow);

/// The day the moment [at] falls on in the business [w] of [visit], `yyyy-mm-dd`.
String _dayOf(DemoFixture? visit, String w, DateTime at) {
  final zone = visit?.workspaces.target(w)?.timezone;
  return isoDay(zone == null ? demoDateOf(at) : demoWallClockOr(at, zone));
}

/// What an entry says of its team, for one nobody was named on.
const _Row _noTeam = {'worker': null, 'done_on': null};

/// What an entry says of its goods and whether it is billed, for one of which nothing was said.
const _Row _noGoods = {'billable': true, 'quantity': null, 'unit': null, 'item': null, 'variant': null};

/// What the [book] answers the question [op] with [data]: all of it, as apps of before ask, or one of its parts,
/// whose days are those of the reader's zone; costs are in it only for a reader who buys.
_Row _read(
  _Book book,
  StandaloneInvoiceCommands Function() sales,
  String op,
  _Row data,
  DemoProjectBookings bookings,
  ({bool buys, String? zone, int? Function(_Row e) netOf}) reader,
) {
  final whole = op == 'list';
  final listed = _listed(
    book,
    sales,
    bookings,
    buys: reader.buys,
    states: !whole || data['states'] == true,
    netOf: whole ? null : reader.netOf,
  );
  return whole ? listed : demoProjectPart(listed, op, data, buys: reader.buys, zone: reader.zone);
}

/// What the [book] answers a person: how far each entry is by the drafts of [sales], and the cost budgets and what
/// suppliers do for it only when they manage purchases ([buys]). Members' time that waits or came back is in it only when the
/// app asks for the [states].
_Row _listed(
  _Book book,
  StandaloneInvoiceCommands Function() sales,
  DemoProjectBookings bookings, {
  required bool buys,
  bool states = false,
  int? Function(_Row e)? netOf,
}) => {
  'projects': [
    for (final p in book.projects)
      if (buys) p else {...p}..remove('cost_budget'),
  ],
  'entries': [
    for (final e in book.entries)
      if ((buys || e['supplier'] == null) && (states || e['review'] == null))
        {
          ..._noTeam,
          ..._noGoods,
          ...e,
          if (netOf != null && e['sell_gross'] == true) 'sell_net': netOf(e),
          ...bookings.shownOn(e),
          if (e['review'] case final review?) 'state': review else ...demoProjectStateShown(e, sales),
        }..removeWhere(
          (key, value) =>
              _unsaid.contains(key) ||
              !buys && _bought.contains(key) ||
              key == 'milestone' && (!states || value == null),
        ),
  ],
};

/// What an entry says of its supplier and its cost.
const _bought = {'supplier', 'cost', 'cost_net', 'bill'};

/// The figure [op] over all projects of the [book] for the months [data] names, with the drafts, orders and bills the
/// business keeps [beside] them.
_Row _overAll(
  _Book book,
  DemoFixture? visit,
  String w,
  String op,
  _Row data,
  ({StandaloneInvoiceCommands Function() sales, DemoProjectRecords records}) beside,
) {
  final (:sales, :records) = beside;
  final months = DemoProjectMonths(
    from: data['from']! as String,
    to: data['to']! as String,
    today: _todayOf(visit, w),
  );
  if (op == demoProjectFigureOps.hours) {
    return demoProjectHours(book.projects, book.entries, months, stateOf: (e) => demoProjectEntryState(e, sales));
  }
  return demoProjectMargin(
    [for (final p in book.projects) _booksOn(book, visit, w, p['id'], sales, records)],
    months,
    decimals: _decimalsOf(visit, w),
    currency: _currencyOf(visit, w) ?? 'EUR',
  );
}

/// Where the project of [kept] stands on the day it is in the business [w] of [visit].
_Row _overview(DemoProjectBooks kept, DemoFixture? visit, String w, {required bool buys}) => demoProjectOverview(
  kept.row,
  kept.work,
  at: (now: demoSeedNow, today: _todayOf(visit, w)),
  decimals: _decimalsOf(visit, w),
  books: kept,
  buys: buys,
);

/// What the entry [e] of the [book] of the business [w] of [visit], whose price has the VAT in it, comes to before VAT.
int? _netOf(_Book book, DemoFixture? visit, String w, _Row e, StandaloneInvoiceCommands Function() sales) =>
    demoProjectSalesNet(
      w,
      book.projects.firstWhere((p) => p['id'] == e['project']),
      e,
      currency: _currencyOf(visit, w) ?? 'EUR',
      sales: sales(),
    );

/// What belongs to the project [id] of the [book] beside its work: of the [records] of the business [w] of [visit] what
/// names the project, and the invoices its work went on in [sales]. A project the book does not have is refused.
DemoProjectBooks _booksOn(
  _Book book,
  DemoFixture? visit,
  String w,
  Object? id,
  StandaloneInvoiceCommands Function() sales,
  DemoProjectRecords records,
) => DemoProjectBooks(
  row: book.projects.firstWhere((p) => p['id'] == id, orElse: () => throw demoProjectRefused('project', 'unknown')),
  work: [
    for (final e in book.entries)
      if (e['project'] == id && e['review'] == null) e,
  ],
  records: records,
  sales: () => switch (sales()) {
    final DemoStandaloneInvoiceCommands commands => commands,
    _ => throw StateError('Unknown action'),
  },
  currency: _currencyOf(visit, w),
  dayOf: (at) => _dayOf(visit, w, at),
  netOf: (e) => _netOf(book, visit, w, e, sales),
);

/// Refuses that [op] files the cost budget of a project, for a person who does not manage purchases.
void _checkNoCosts(String op, _Row data) {
  if (!const {'create', 'update'}.contains(op) || !data.containsKey('cost_budget')) return;
  throw Refusal(
    code: DkCode.dkn01,
    message: 'purchase access required',
    details: jsonEncode({'reason': 'purchases'}),
  );
}

/// The facts of a project nobody chose yet.
const _Row _noFacts = {
  'lead': null,
  'supply': null,
  'vat_rate_id': null,
  'cost_budget': null,
  'closed_on': null,
  ...demoNoPlace,
};

/// The project [data] is about; null for a new one.
_Row? _projectOf(_Book book, _Row data) => book.projects.where((p) => p['id'] == data['id']).firstOrNull;

/// What the book keeps of the project [data] files: amounts are numbers once filed, as the server answers them.
_Row _kept(_Row data) => {
  ...data,
  for (final key in const ['budget', 'cost_budget'])
    if (data[key] case final String amount) key: num.parse(amount),
}..remove('expected_revision');

/// The most a project may cost, as on the server.
const _largestBudget = 999999999999;

/// Refuses what of [data] the business [w] of [visit] does not have, as the server does: who leads must be active, a kind
/// of service known and a rate in use, unless the project [kept] holds it already. A door without a visit knows neither
/// members nor rates and takes them as they come.
void _checkFacts(DemoFixture? visit, String w, _Row? kept, _Row data) {
  final lead = data['lead'];
  if (visit != null && lead is String && lead != kept?['lead'] && !visit.workspaces.isActivePerson(lead)) {
    throw demoProjectRefused('lead', 'unknown');
  }
  if (!const [null, 'general', 'property'].contains(data['supply'])) throw demoProjectRefused('supply', 'unknown');
  demoCheckProjectPlace(kept, data);
  final rate = data['vat_rate_id'];
  if (visit != null && rate != null && rate != kept?['vat_rate_id']) {
    final rates = visit.money.vatRatesOfCreated[w] ?? visit.money.vatRates;
    if (!rates.any((r) => r.id == rate && r.active)) throw demoProjectRefused('vat_rate_id', 'unknown');
  }
  if (data['cost_budget'] case final String amount) {
    if (num.parse(amount) <= 0) throw demoProjectRefused('cost_budget', 'not_positive');
    if (num.parse(amount) > _largestBudget) throw demoProjectRefused('cost_budget', 'too_large');
  }
}

/// The currency of the business [w] of [visit]; null without a visit.
String? _currencyOf(DemoFixture? visit, String w) => visit?.workspaces.target(w)?.currencyCode;

/// The decimals of the currency of the business [w] of [visit]; two without a visit.
int _decimalsOf(DemoFixture? visit, String w) => switch (_currencyOf(visit, w)) {
  final code? => Currencies.minorDigits(code),
  null => 2,
};

/// Carries out [op] with [data] on the project it names, or on one of its entries; [team] says who may be given work, and
/// [milestones] what a new entry is for.
Future<_Row> _onProject(
  _Book book,
  String w,
  String op,
  _Row data,
  DemoProjectDocuments documents,
  ({DemoProjectTeam team, DemoProjectMilestones milestones}) within,
) async {
  final (:team, :milestones) = within;
  final project = book.projects.where((p) => p['id'] == data['project']).firstOrNull;
  if (project == null) throw const Refusal(code: PgCode.noDataFound, message: 'unknown project');
  final id = data[op == 'invoice' ? 'request_id' : 'id'];
  demoCheckProjectOpen(project, op, data, answered: book.asked.containsKey('$op:$id'));
  final all = [
    for (final e in book.entries)
      if (e['project'] == project['id']) e,
  ];
  // members' time is no work of the project before somebody accepts it
  final work = [
    for (final e in all)
      if (e['review'] == null) e,
  ];
  final invoicing = DemoProjectInvoicing(w, project, work, documents);
  if (op == 'close_project') {
    final awaiting = all.where((e) => e['review'] == demoTimeAwaiting).length;
    final wait = milestones.awaiting(project['id']);
    return invoicing.close(data, team.today, awaiting: awaiting, milestones: wait) ? _replayed : {};
  }
  if (op == 'reopen_project') return invoicing.reopen() ? _replayed : {};
  if (op == 'add' || op == 'convert') {
    if (_asked(book, op, data)) return _replayed;
    DemoInvoiceGoods? goods() => switch (documents.sales()) {
      final DemoStandaloneInvoiceCommands commands => commands.goods,
      _ => null,
    };
    _checkBilled(data);
    demoCheckGoods(data, goods);
    final kept = {...milestones.marked(data), ...demoGoodsKept(data, goods)};
    _file(book, project, kept, team, converting: op == 'convert');
    _keep(book, op, data);
    return {};
  }
  if (op == 'invoice') return invoicing.invoice(data, book.asked);
  final e = all.where((r) => r['id'] == id).firstOrNull;
  if (e == null && op == 'remove') return _replayed;
  if (e == null) throw const Refusal(code: PgCode.noDataFound, message: 'unknown entry');
  return _onEntry(book, e, op, data, invoicing, team);
}

/// Carries out [op] with [data] on the entry [e] of a project: who does it, whether it is billed, its documents, or
/// taking it out.
Future<_Row> _onEntry(
  _Book book,
  _Row e,
  String op,
  _Row data,
  DemoProjectInvoicing invoicing,
  DemoProjectTeam team,
) async {
  if (demoTeamOperations.contains(op)) return team.change(op, e, data) ? _replayed : {};
  if (op == 'rate') return team.rate(e, data) ? _replayed : {};
  if (e['review'] case final review? when review == demoTimeAwaiting || op != 'remove') {
    throw demoProjectRefused('id', 'not_ready', more: {'state': review});
  }
  if (op == 'set_billable') return invoicing.setBillable(e, data) ? _replayed : {};
  final open = const [null, demoEntryReady, demoEntryNotBillable].contains(invoicing.stateOf(e));
  if (op == 'remove') demoKeepMilestoneLine(e);
  if (op == 'remove' && open && e['bill'] == null) {
    book.entries.remove(e);
    return {};
  }
  if (op == 'draft' && e['invoice'] != null) return invoicing.draft(e['invoice']! as String);
  if (op != 'bill' || !const {'Time', 'Sale', 'Purchase'}.contains(e['kind'])) {
    throw demoProjectRefused('op', 'invalid');
  }
  await invoicing.bill(e);
  return {};
}

/// Whether the request [op] with [data] was carried out before; other content under its id is refused. An event
/// converted with other values is told apart by the event itself, which is one no more.
bool _asked(_Book book, String op, _Row data) {
  final before = book.asked['$op:${data['id']}'];
  if (before?.content == jsonEncode(data)) return true;
  final held = op == 'create' ? book.projects : book.entries;
  if (op != 'convert' && (before != null || held.any((r) => r['id'] == data['id']))) {
    throw const Refusal(code: DkCode.dkg30, message: 'this id already holds another record');
  }
  return false;
}

/// Keeps the request [op] with [data] as carried out.
void _keep(_Book book, String op, _Row data) =>
    book.asked['$op:${data['id']}'] = (content: jsonEncode(data), draft: null, bills: const []);

/// Refuses new work of [data] whose price does not go with what it says of being billed: time that is not billable takes
/// none, billable time and every sale need one, and only such a price may have the VAT in it.
void _checkBilled(_Row data) {
  final own = data['billable'] == false, priced = data['sell'] != null;
  if (own && data['kind'] != 'Time') throw demoProjectRefused('billable', 'unexpected');
  if (own && priced) throw demoProjectRefused('sell', 'unexpected');
  if (own && data['extra'] == true) throw demoProjectRefused('extra', 'unexpected');
  if (!own && !priced && const {'Time', 'Sale'}.contains(data['kind'])) throw demoProjectRefused('sell', 'missing');
  if (data['sell_gross'] == true && (!priced || !const {'Time', 'Sale'}.contains(data['kind']))) {
    throw demoProjectRefused('sell_gross', 'unexpected');
  }
}

/// Refuses an amount of [data] with more than [decimals] decimals.
void _checkDecimals(_Row data, int decimals) {
  for (final field in const ['sell', 'cost', 'cost_net', 'budget', 'cost_budget']) {
    if (data[field] case final amount? when ExactDecimal.parse(withoutEmptyDecimals('$amount')).scale > decimals) {
      throw demoProjectRefused(field, 'precision', digits: decimals);
    }
  }
}

/// #5012 -- Kessler Conseil's project, for the freelancer's walk: the Domaine des Aires' website, two hours of design
/// recorded two days ago at 10:00, a hosting sold yesterday, the proofs bought from the printer yesterday, a review
/// planned tomorrow at 09:00 (on the calendar, not invoiced) and three hours of writing planned for next week. The
/// work is the owner's, who is alone in the business.
_Book _kesslerBook() {
  final today = demoDateOf(demoSeedNow), owner = DemoPersona.member.person.memberId;
  String day(int offset) => isoDay(DateTime(today.year, today.month, today.day + offset));
  String at(int offset, int hour) =>
      demoAt(today.year, today.month, today.day + offset, hour).toIso8601String();
  return (
    projects: <_Row>[
      {
        'id': demoKesslerProjectId,
        'title': 'Vineyard website',
        'category': 'Consulting',
        'category_id': null,
        'customer': 'kessler-customer-aires',
        'starts': day(-14),
        'ends': null,
        'hours': 20,
        'budget': 2000,
        ..._noFacts,
        'revision': 1,
      },
    ],
    entries: <_Row>[
      {'id': 'kessler-entry-texts', 'project': demoKesslerProjectId, 'kind': 'Time', 'label': 'Page texts',
        'day': day(7), 'minutes': 180, 'sell': 90, 'worker': owner},
      {'id': 'kessler-entry-review', 'project': demoKesslerProjectId, 'kind': 'Event', 'label': 'Review',
        'day': day(1), 'at_time': at(1, 9), 'minutes': 60, 'worker': owner},
      {'id': 'kessler-entry-proofs', 'project': demoKesslerProjectId, 'kind': 'Purchase',
        'label': 'Printed proofs', 'day': day(-1), 'minutes': 1, 'supplier': demoKesslerPrinter.id, 'cost_net': 45},
      {'id': 'kessler-entry-hosting', 'project': demoKesslerProjectId, 'kind': 'Sale', 'label': 'Hosting',
        'day': day(-1), 'minutes': 1, 'sell': 120},
      {'id': 'kessler-entry-design', 'project': demoKesslerProjectId, 'kind': 'Time', 'label': 'Design',
        'day': day(-2), 'at_time': at(-2, 10), 'minutes': 120, 'sell': 90, 'worker': owner},
    ],
    milestones: <_Row>[],
    asked: {},
  );
}

/// Changes the project with the id of [data] to its values, as the server
/// does: refused when it is unknown or entries would lie outside its period,
/// with the server's detail naming how many. A change that names the revision it was opened on is refused when the project
/// changed since; asked again with the same values it is answered as done.
_Row _change(_Book book, _Row data) {
  final current = _projectOf(book, data);
  if (current == null) throw StateError('Unknown project');
  final at = book.projects.indexOf(current);
  final next = {...current, ..._kept(data), ...demoPlaceJudgedAnew(current, data)};
  final seen = data['expected_revision'] as int?;
  final revision = current['revision']! as int;
  if (seen != null && seen != revision) {
    if (revision == seen + 1 && next.keys.every((k) => next[k] == current[k])) {
      return {..._replayed, 'revision': revision};
    }
    throw Refusal(
      code: DkCode.dk409,
      message: 'the project changed',
      details: jsonEncode({'reason': 'project_changed'}),
    );
  }
  final starts = data['starts'] as String;
  final ends = data['ends'] as String?;
  final outside = book.entries.where((e) {
    if (e['project'] != data['id']) return false;
    final day = e['day'] as String;
    return day.compareTo(starts) < 0 || ends != null && day.compareTo(ends) > 0;
  }).length;
  if (outside > 0) {
    throw Refusal(
      code: DkCode.dkg11,
      message: 'entries lie outside the project dates',
      details: jsonEncode({
        'field': 'day',
        'reason': 'outside_project',
        'entries': outside,
      }),
    );
  }
  book.projects[at] = {...next, 'revision': revision + 1};
  return seen == null ? {} : {'revision': revision + 1};
}

/// Adds the entry [data] inside the project's period, done by whom [team] says; [converting] replaces the scheduled
/// event it was made from.
void _file(_Book book, _Row project, _Row data, DemoProjectTeam team, {required bool converting}) {
  final event = converting
      ? book.entries.where((r) => r['id'] == data['id'] && r['kind'] == 'Event').firstOrNull
      : null;
  if (converting && event == null) throw demoEventChanged();
  // time made of an event with a booking keeps the times of the booking
  if (event?['reservation'] != null) {
    data = {...data, for (final k in const ['day', 'at_time', 'minutes', 'reservation']) k: event![k]};
  }
  final place = (data['place'] as String? ?? '').trim();
  if (place.isNotEmpty && data['kind'] != 'Event') throw demoProjectRefused('place', 'unexpected');
  if (place.length > 120) throw demoProjectRefused('place', 'too_long');
  final worker = team.workerOf(data, event: event);
  final day = data['day'] as String;
  if (day.compareTo(project['starts'] as String) < 0 ||
      project['ends'] != null && day.compareTo(project['ends'] as String) > 0) {
    throw demoProjectRefused('day', 'outside_project');
  }
  book.entries.remove(event);
  book.entries.insert(0, {
    ...data,
    'worker': worker,
    'place': place.isEmpty ? null : place,
    for (final k in ['sell', 'cost', 'cost_net'])
      if (data[k] != null) k: num.parse(data[k] as String),
  });
}
