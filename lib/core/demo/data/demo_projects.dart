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
import '../seed/demo_freelancer_seed.dart' show demoKesslerPrinter;
import 'demo_project_overview.dart';
import 'demo_project_team.dart';
import 'money/demo_standalone_invoice_commands.dart';
import 'money/standalone/demo_standalone_domain.dart';
import 'purchases/demo_purchases_domain.dart';
import 'workspace_repository.dart' show FakeWorkspaceMembership;

/// One JSON object of the projects door.
typedef _Row = Map<String, Object?>;

/// The projects of one business, what was recorded on them, and the requests carried out, by operation and id: what each
/// one held and the draft it made.
typedef _Book = ({List<_Row> projects, List<_Row> entries, Map<String, ({String content, String? draft})> asked});

/// The answer to a request that was carried out before.
const _Row _replayed = {'replayed': true};

/// The books of a visit, by business. They belong to the visit and not to the person it is looked at through; kept beside
/// the fixture and not in it: the fixture knows no projects.
final _booksOf = Expando<Map<String, _Book>>('demo projects');

/// The Demo's projects door, in memory for the [visit], whichever person looks; without one, for this door alone. Its
/// drafts go through Money's own [sales] and [purchases], as the server's do. [vatPercent] is the business's own rate,
/// which the bill of a cost before VAT states. Only a [viewer] who manages purchases sees and changes a cost budget;
/// without one, whoever asks may.
Future<Map<String, Object?>> Function(String, String, Map<String, Object?>)
demoProjects(
  StandaloneInvoiceCommands Function() sales,
  PurchaseRepository Function() purchases, {
  double Function()? vatPercent,
  DemoFixture? visit,
  DemoViewer? viewer,
}) {
  final books = visit == null ? <String, _Book>{} : _booksOf[visit] ??= {};
  return (w, op, data) async {
    final buys = viewer?.managesPurchases ?? true;
    final book = books.putIfAbsent(
      w,
      () => w == demoFreelancerSpaceId ? _kesslerBook() : (projects: <_Row>[], entries: <_Row>[], asked: {}),
    );
    if (op == 'list') {
      return _listed(book, buys: buys);
    }
    if (op == 'overview') {
      return _overview(book, visit, w, data['project'], sales, buys: buys);
    }
    if (!buys) _checkNoCosts(op, data);
    if (const {'create', 'add', 'convert', 'remove'}.contains(op) && data['id'] == null) {
      throw demoProjectRefused('id', 'missing');
    }
    if (op == 'create' && _asked(book, op, data)) return _replayed;
    if (const {'create', 'update', 'add', 'convert'}.contains(op)) _checkDecimals(data, _decimalsOf(visit, w));
    if (op == 'create' || op == 'update') _checkFacts(visit, w, _projectOf(book, data), data);
    if (op == 'create') {
      book.projects.add({..._noFacts, ..._kept(data), 'revision': 1});
      _keep(book, op, data);
      return {};
    }
    if (op == 'update') {
      return _change(book, data);
    }
    final documents = (sales: sales, purchases: purchases, vatPercent: vatPercent?.call() ?? 0, buys: buys);
    return _onProject(book, w, op, data, documents, _teamOf(visit, w, viewer));
  };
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
String _todayOf(DemoFixture? visit, String w) {
  final now = demoSeedNow, zone = visit?.workspaces.target(w)?.timezone;
  return isoDay(zone == null ? demoDateOf(now) : demoWallClockOr(now, zone));
}

/// What an entry says of its team, for one nobody was named on.
const _Row _noTeam = {'worker': null, 'done_on': null};

/// What the [book] answers a person: the cost budgets, and what suppliers do for it, only when they manage purchases
/// ([buys]).
_Row _listed(_Book book, {required bool buys}) => {
  'projects': [
    for (final p in book.projects)
      if (buys) p else {...p}..remove('cost_budget'),
  ],
  'entries': [
    for (final e in book.entries)
      if (buys || e['supplier'] == null)
        {..._noTeam, ...e}..removeWhere((key, _) => !buys && _bought.contains(key)),
  ],
};

/// What an entry says of its supplier and its cost.
const _bought = {'supplier', 'cost', 'cost_net', 'bill'};

/// Where the project [id] of the [book] stands on the day of its business [w]; one the book does not hold is refused.
_Row _overview(
  _Book book,
  DemoFixture? visit,
  String w,
  Object? id,
  StandaloneInvoiceCommands Function() sales, {
  required bool buys,
}) {
  final project = book.projects.where((p) => p['id'] == id).firstOrNull;
  if (project == null) throw demoProjectRefused('project', 'unknown');
  return demoProjectOverview(
    project,
    [
      for (final e in book.entries)
        if (e['project'] == id) e,
    ],
    at: (now: demoSeedNow, today: _todayOf(visit, w)),
    decimals: _decimalsOf(visit, w),
    sales: () => switch (sales()) {
      final DemoStandaloneInvoiceCommands commands => commands,
      _ => throw StateError('Unknown action'),
    },
    buys: buys,
  );
}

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
const _Row _noFacts = {'lead': null, 'supply': null, 'vat_rate_id': null, 'cost_budget': null};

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

/// Where the documents of a project are made, the VAT a supplier's bill states, and whether the person manages
/// purchases and so may bill the work of a supplier.
typedef _Documents = ({
  StandaloneInvoiceCommands Function() sales,
  PurchaseRepository Function() purchases,
  double vatPercent,
  bool buys,
});

/// The decimals of the currency of the business [w] of [visit]; two without a visit.
int _decimalsOf(DemoFixture? visit, String w) =>
    switch (visit?.workspaces.target(w)?.currencyCode) {
      final code? => Currencies.minorDigits(code),
      null => 2,
    };

/// Carries out [op] with [data] on the project it names, or on one of its entries; [team] says who may be given work.
Future<_Row> _onProject(
  _Book book,
  String w,
  String op,
  _Row data,
  _Documents documents,
  DemoProjectTeam team,
) async {
  final project = book.projects.where((p) => p['id'] == data['project']).firstOrNull;
  if (project == null) throw const Refusal(code: PgCode.noDataFound, message: 'unknown project');
  if (op == 'add' || op == 'convert') {
    if (_asked(book, op, data)) return _replayed;
    _file(book, project, data, team, converting: op == 'convert');
    _keep(book, op, data);
    return {};
  }
  if (op == 'invoice') return _invoiceOnce(book, w, project, data, documents);
  final e = book.entries.where((r) => r['id'] == data['id'] && r['project'] == project['id']).firstOrNull;
  if (e == null && op == 'remove') return _replayed;
  if (e == null) throw const Refusal(code: PgCode.noDataFound, message: 'unknown entry');
  if (demoTeamOperations.contains(op)) return team.change(op, e, data) ? _replayed : {};
  if (op == 'remove' && e['invoice'] == null && e['bill'] == null) {
    book.entries.remove(e);
    return {};
  }
  final commands = documents.sales();
  if (op == 'draft' && commands is DemoStandaloneInvoiceCommands) {
    return _draft(commands, e['invoice']! as String);
  }
  if (op != 'bill') throw demoProjectRefused('op', 'invalid');
  await _bill(commands, documents.purchases(), w, project, e, documents.vatPercent);
  return {};
}

/// The invoice draft of [project] under the request of [data]: made once, and answered as it stands when asked again.
Future<_Row> _invoiceOnce(_Book book, String w, _Row project, _Row data, _Documents documents) async {
  final commands = documents.sales();
  if (commands is! DemoStandaloneInvoiceCommands) throw StateError('Unknown action');
  if (_draftAsked(book, data) case final draft?) {
    if (commands.drafts[draft] == null) throw demoProjectRefused('draft', 'unknown');
    return {..._draft(commands, draft), ..._replayed};
  }
  final made = await _invoice(commands, w, book, project, documents);
  if (data['request_id'] case final String id) {
    book.asked['invoice:$id'] = (content: '${data['project']}', draft: made['draft_id'] as String);
  }
  return made;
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
    book.asked['$op:${data['id']}'] = (content: jsonEncode(data), draft: null);

/// The draft the invoice request of [data] made before, null for a new one; an id used for another project is refused.
String? _draftAsked(_Book book, _Row data) {
  final before = book.asked['invoice:${data['request_id']}'];
  if (before != null && before.content != '${data['project']}') {
    throw const Refusal(code: DkCode.dkg30, message: 'this id was used for another project');
  }
  return before?.draft;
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
        'id': 'kessler-project-website',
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
      {'id': 'kessler-entry-texts', 'project': 'kessler-project-website', 'kind': 'Time', 'label': 'Page texts',
        'day': day(7), 'minutes': 180, 'sell': 90, 'worker': owner},
      {'id': 'kessler-entry-review', 'project': 'kessler-project-website', 'kind': 'Event', 'label': 'Review',
        'day': day(1), 'at_time': at(1, 9), 'minutes': 60, 'worker': owner},
      {'id': 'kessler-entry-proofs', 'project': 'kessler-project-website', 'kind': 'Purchase',
        'label': 'Printed proofs', 'day': day(-1), 'minutes': 1, 'supplier': demoKesslerPrinter.id, 'cost_net': 45},
      {'id': 'kessler-entry-hosting', 'project': 'kessler-project-website', 'kind': 'Sale', 'label': 'Hosting',
        'day': day(-1), 'minutes': 1, 'sell': 120},
      {'id': 'kessler-entry-design', 'project': 'kessler-project-website', 'kind': 'Time', 'label': 'Design',
        'day': day(-2), 'at_time': at(-2, 10), 'minutes': 120, 'sell': 90, 'worker': owner},
    ],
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
  final next = {...current, ..._kept(data)};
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
    for (final k in ['sell', 'cost', 'cost_net'])
      if (data[k] != null) k: num.parse(data[k] as String),
  });
}

/// The sales draft [id] as it stands now, in the words the invoice editor reads.
_Row _draft(DemoStandaloneInvoiceCommands commands, String id) {
  final d = commands.drafts[id]!;
  return {
    'issued': d.invoiceId,
    'draft_id': id,
    'customer': d.draft.subjectMemberId,
    'day': d.draft.serviceDay,
    'due': d.draft.dueDay,
    'order': d.draft.purchaseOrder,
    'reference': d.draft.buyerReference,
    'revision': d.revision,
    'lines': d.draft.linesWire(),
  };
}

/// One sales draft of the open time and sales of [project] the person may bill, as the server makes it: the time first,
/// then the sales, each in the order it was done and named after the project; a partner's time also makes its supplier
/// bill. Nothing open is refused.
Future<_Row> _invoice(
  DemoStandaloneInvoiceCommands sales,
  String w,
  _Book book,
  _Row project,
  _Documents documents,
) async {
  final open = [
    for (final e in book.entries)
      if (e['project'] == project['id'] && (e['kind'] == 'Time' || e['kind'] == 'Sale') &&
          e['invoice'] == null && e['bill'] == null && (documents.buys || e['supplier'] == null))
        e,
  ]..sort((a, b) {
      final kind = (b['kind'] as String).compareTo(a['kind'] as String);
      return kind != 0 ? kind : (a['day'] as String).compareTo(b['day'] as String);
    });
  if (open.isEmpty) {
    throw Refusal(
      code: DkCode.dkg11,
      message: 'nothing open to invoice',
      details: jsonEncode({'field': 'entries', 'reason': 'none_open'}),
    );
  }
  final last = open.map((e) => e['day'] as String).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
  final saved = await sales.saveDraft(
    workspaceId: w,
    draft: StandaloneDraft(
      subjectMemberId: project['customer'] as String,
      serviceDate: DateTime.parse(last),
      dueOn: DateTime.parse(last),
      lines: [
        for (final e in open)
          StandaloneLine(
            description: '${project["title"]} · ${e["label"]}',
            quantity: e['kind'] == 'Time' ? demoHours(e['minutes'] as int) : '1',
            unitCode: e['kind'] == 'Time' ? 'hour' : 'piece',
            unitLabel: e['kind'] == 'Time' ? 'h' : 'pc',
            unEceCode: e['kind'] == 'Time' ? 'HUR' : 'C62',
            unitPrice: '${e['sell']}',
            supply: project['supply'] as String? ?? 'general',
            vatRateId: project['vat_rate_id'] as String?,
          ),
      ],
    ),
  );
  for (final e in open) {
    e['invoice'] = saved.draftId;
    await _bill(sales, documents.purchases(), w, project, e, documents.vatPercent);
  }
  return _draft(sales, saved.draftId);
}

/// Makes the sales draft and, with a supplier, the supplier bill of [e]: a cost before VAT makes a bill that states its
/// VAT at [vatPercent], a cost with VAT is the bill's own amount.
Future<void> _bill(
  StandaloneInvoiceCommands sales,
  PurchaseRepository purchases,
  String w,
  _Row project,
  _Row e,
  double vatPercent,
) async {
  final entryId = '${e['id']}';
  final timed = e['kind'] == 'Time';
  final minutes = timed ? e['minutes'] as int : 60;
  final quantity = minutes / 60;
  final description = '${project["title"]} · ${e["label"]}';
  final day = DateTime.parse(e['day'] as String);
  if (e['invoice'] == null && e['kind'] != 'Purchase') {
    final saved = await sales.saveDraft(
      workspaceId: w,
      draft: StandaloneDraft(
        subjectMemberId: project['customer'] as String,
        serviceDate: day,
        dueOn: day,
        lines: [
          StandaloneLine(
            description: description,
            quantity: demoHours(minutes),
            unitCode: timed ? 'hour' : 'piece',
            unitLabel: timed ? 'h' : 'pc',
            unEceCode: timed ? 'HUR' : 'C62',
            unitPrice: '${e['sell']}',
            supply: project['supply'] as String? ?? 'general',
            vatRateId: project['vat_rate_id'] as String?,
          ),
        ],
      ),
    );
    e['invoice'] = saved.draftId;
  }
  if (e['supplier'] != null && e['bill'] == null) {
    final net = e['cost_net'] as num?;
    final asked = ((net ?? e['cost'] as num) * quantity * 100).round();
    final tax = net == null || vatPercent == 0 ? null : (asked * vatPercent / 100).round();
    e['bill'] = await purchases.saveDraft(
      w,
      entryId,
      PurchaseBillDraft.withLines(
        supplierId: e['supplier'] as String,
        lines: [PurchaseLineDraft(grossCents: asked + (tax ?? 0), taxCents: tax, description: description)],
      ),
    );
  }
}
