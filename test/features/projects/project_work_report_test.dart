// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work of a project as a report: what a filter keeps and how an address holds it, what the shown rows come to, and the
// file made of them. The figures are held against the Demo's own book, which reckons the overview as the server does.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_amount.dart';
import 'package:deskilo/features/projects/domain/project_invoice_choice.dart';
import 'package:deskilo/features/projects/domain/project_rules.dart';
import 'package:deskilo/features/projects/domain/project_work_columns.dart';
import 'package:deskilo/features/projects/domain/project_work_csv.dart';
import 'package:deskilo/features/projects/domain/project_work_filter.dart';
import 'package:deskilo/features/projects/domain/project_work_report.dart';
import 'package:flutter_test/flutter_test.dart';

/// The day of the tests, on which the Demo's book is asked too.
const _today = '2026-12-22';

/// An entry of P3 as the app files it.
Map<String, Object?> _filed(String id, String kind, String day, {int minutes = 0, String? sell}) => {
  'id': id,
  'project': 'p-3',
  'kind': kind,
  'label': id,
  'day': day,
  'minutes': minutes,
  'sell': sell,
  'cost_net': null,
  'supplier': null,
};

/// P3 in the Demo: 25 posted hours of which 23 are billable, materials, and an hour planned for much later.
Future<ProjectRepository> _p3() async {
  final door = demoProjects(() => throw StateError('no sales'), () => throw StateError('no purchases'));
  await door('w', 'create', {'id': 'p-3', 'title': 'P3', 'category': '', 'customer': 'c-1', 'starts': '2026-01-01'});
  for (final row in [
    _filed('t-1', 'Time', '2026-02-02', minutes: 600, sell: '90'),
    _filed('t-2', 'Time', '2026-02-03', minutes: 730, sell: '95'),
    _filed('t-3', 'Time', '2026-02-04', minutes: 50, sell: '85.55'),
    _filed('t-4', 'Time', '2026-02-05', minutes: 120, sell: '95'),
    _filed('s-1', 'Sale', '2026-02-05', sell: '540'),
    _filed('t-9', 'Time', '2099-01-01', minutes: 60, sell: '95'),
  ]) {
    await door('w', 'add', row);
  }
  await door('w', 'set_billable', {'id': 't-4', 'project': 'p-3', 'billable': false});
  return ProjectRepository(door);
}

/// An entry as the page has it.
ProjectEntry _entry(
  String id, {
  ProjectKind kind = ProjectKind.time,
  String day = '2026-12-01',
  int minutes = 60,
  String? sell = '80',
  String? costNet,
  String? cost,
  String? member,
  String? supplier,
  String? milestone,
  ProjectEntryState? state = ProjectEntryState.ready,
  String? label,
}) => ProjectEntry(
  id: id,
  project: 'p-3',
  kind: kind,
  label: label ?? id,
  day: day,
  minutes: minutes,
  sell: sell == null ? null : projectAmount(num.parse(sell)),
  costNet: costNet == null ? null : projectAmount(num.parse(costNet)),
  cost: cost == null ? null : projectAmount(num.parse(cost)),
  doer: (member: member),
  supplier: supplier,
  milestone: milestone,
  state: state,
);

ProjectWorkReport _report(
  List<ProjectEntry> entries, {
  ProjectWorkFilter filter = const ProjectWorkFilter(),
  bool seesCost = true,
}) => ProjectWorkReport.of(entries, filter, today: _today, digits: 2, seesCost: seesCost);

List<String> _ids(ProjectWorkReport report) => [for (final e in report.rows) e.id];

/// The file of [report], line by line, without the quotes around its texts.
List<String> _file(ProjectWorkReport report, {bool milestones = true}) => const LineSplitter().convert(
  utf8.decode(
    projectWorkCsv(
      report,
      currency: 'EUR',
      milestones: milestones,
      head: const [('Period', '1 – 31 Dec 2026'), ('Basis', '=By work day')],
      words: ProjectWorkWords(
        titleOf: (column) => column.name,
        kindOf: (e) => e.kind.name,
        personOf: (e) => e.worker ?? '',
        supplierOf: (e) => e.supplier ?? '',
        milestoneOf: (e) => e.milestone ?? '',
        quantityOf: (e) => '',
        stateOf: (e) => e.state?.name ?? '',
      ),
    ),
  ).replaceAll('"', ''),
);

void main() {
  test('without a filter the totals of P3 are those of the overview and of the selection', () async {
    final repository = await _p3();
    final overview = await repository.overview('w', 'p-3');
    final entries = (await repository.work('w', 'p-3')).entriesOf('p-3');
    final totals = _report(entries).totals;

    expect(totals.minutes, 25 * 60);
    expect(totals.minutes, overview.minutesPosted);
    expect(totals.billableMinutes, 23 * 60);
    expect(totals.net, overview.sales.done);
    expect(totals.laterNet, overview.sales.planned);
    expect(totals.laterMinutes, 60);

    final choice = ProjectInvoiceChoice.of(entries, today: _today);
    expect(totals.net, projectAmountUnits(choice.total(2)!, 2).toInt());
    final ready = _report(entries, filter: const ProjectWorkFilter(state: ProjectEntryState.ready));
    expect(ready.totals.net, overview.sales.ready);
  });

  test('a total is one of the rows shown, and cost is named only to who may read it', () {
    final entries = [
      _entry('a', member: 'm-1', costNet: '40'),
      _entry('b', member: 'm-2', minutes: 90, cost: '50'),
      _entry('c', kind: ProjectKind.purchase, sell: null, costNet: '12.5', state: null),
      _entry('d', state: ProjectEntryState.notBillable),
    ];
    final all = _report(entries).totals;
    expect((all.minutes, all.billableMinutes, all.net), (210, 150, 20000));
    expect((all.cost, all.costsWithVat), (5250, 1));

    final one = _report(entries, filter: const ProjectWorkFilter(person: 'm-1')).totals;
    expect((one.minutes, one.net, one.cost, one.costsWithVat), (60, 8000, 4000, 0));

    final without = _report(entries, seesCost: false).totals;
    expect((without.cost, without.costsWithVat), (null, 0));
  });

  test('each choice narrows the rows and leaves their order', () {
    final entries = [
      _entry('new', day: '2026-12-08', milestone: 'm'),
      _entry('sale', kind: ProjectKind.sale, day: '2026-12-07', state: ProjectEntryState.invoiced),
      _entry('nord', day: '2026-12-06', supplier: 's-1'),
      _entry('old'),
      _entry('team', kind: ProjectKind.partner, state: null),
    ];
    expect(_ids(_report(entries)), ['new', 'sale', 'nord', 'old'], reason: 'who is on the team is no work');
    List<String> kept(ProjectWorkFilter filter) => _ids(_report(entries, filter: filter));
    expect(kept(const ProjectWorkFilter(period: ProjectWorkPeriod(from: '2026-12-06', to: '2026-12-07'))), ['sale', 'nord']);
    expect(kept(const ProjectWorkFilter(period: ProjectWorkPeriod(from: '2026-12-07'))), ['new', 'sale']);
    expect(kept(const ProjectWorkFilter(person: 's-1')), ['nord']);
    expect(kept(const ProjectWorkFilter(milestone: 'm')), ['new']);
    expect(kept(const ProjectWorkFilter(milestone: 'gone')), isEmpty);
    expect(kept(const ProjectWorkFilter(kind: ProjectKind.sale)), ['sale']);
    expect(kept(const ProjectWorkFilter(state: ProjectEntryState.invoiced)), ['sale']);
  });

  test('of a member\'s own time only what counts for the project is added up', () {
    MemberTime time(MemberTimeState state) =>
        MemberTime(id: state.name, project: 'p-3', day: _today, label: 'Design', minutes: 60, state: state);
    expect(memberMinutesPosted(MemberTimeState.values.map(time)), 60);
  });

  test('nothing recorded and nothing found are two things', () {
    const gone = ProjectWorkFilter(milestone: 'gone');
    expect(_report([_entry('team', kind: ProjectKind.partner)], filter: gone).recorded, isFalse);
    final none = _report([_entry('a')], filter: gone);
    expect(none.recorded, isTrue);
    expect(none.rows, isEmpty);
  });

  test('an address holds the whole filter and gives it back', () {
    const filter = ProjectWorkFilter(
      period: ProjectWorkPeriod(from: '2026-12-21', to: '2026-12-27'),
      person: 'm-1',
      milestone: 'ms-1',
      kind: ProjectKind.time,
      state: ProjectEntryState.inReview,
    );
    expect(filter.count, 5);
    expect(filter.query['state'], 'in_review');
    final read = ProjectWorkFilter.read((key) => filter.query[key]);
    expect(read.query, filter.query);
    expect(const ProjectWorkFilter().query.values.nonNulls, isEmpty, reason: 'nothing chosen says nothing');
  });

  test('what an address says wrongly is left out', () {
    ProjectWorkFilter read(Map<String, String> query) => ProjectWorkFilter.read((key) => query[key]);
    expect(read({'from': '2026-02-31', 'kind': 'partner', 'state': 'posted', 'person': ' '}).count, 0);
    expect(read({'from': '2026-12-27', 'to': '2026-12-21'}).count, 0);
    expect(read({'to': '2026-12-21', 'from': 'x'}).period, const ProjectWorkPeriod(to: '2026-12-21'));
  });

  test('a week is seven days, over the end of a year and of summer time', () {
    expect(
      ProjectWorkPeriod.weekFrom(DateTime(2026, 12, 28)),
      const ProjectWorkPeriod(from: '2026-12-28', to: '2027-01-03'),
    );
    expect(
      ProjectWorkPeriod.weekFrom(DateTime(2026, 10, 25)),
      const ProjectWorkPeriod(from: '2026-10-25', to: '2026-10-31'),
    );
  });

  test('the file holds the rows shown, with what they were narrowed by', () {
    final entries = [_entry('a', day: '2026-12-08', costNet: '40', member: 'm-1'), _entry('b'), _entry('c', sell: null)];
    final lines = _file(_report(entries, filter: const ProjectWorkFilter(period: ProjectWorkPeriod(to: '2026-12-07'))));
    expect(lines[0], 'Period,1 – 31 Dec 2026');
    expect(lines[1], "Basis,'=By work day");
    expect(lines[2], isEmpty);
    expect(lines[3], 'day,kind,description,person,milestone,minutes,quantity,price,net,state,supplier,cost,costWithVat');
    expect(lines.skip(4), [
      '2026-12-01,time,b,,,60,,80.00,80.00,ready,,,',
      '2026-12-01,time,c,,,60,,,,ready,,,',
    ]);
  });

  test('hours without a price count with their cost, and have no price anywhere, never 0.00', () {
    final own = _entry('own', minutes: 120, sell: null, costNet: '40', state: ProjectEntryState.notBillable);
    final report = _report([_entry('sold'), own]);
    final totals = report.totals;
    expect((totals.minutes, totals.billableMinutes, totals.net, totals.cost), (180, 60, 8000, 8000));
    expect(_file(report).last, '2026-12-01,time,own,,,120,,,,notBillable,,80.00,');
    expect(_report([own]).totals.net, 0);
    final choice = ProjectInvoiceChoice.of([own], today: _today);
    expect(choice.offered, isEmpty);
    expect(choice.withheld.single.id, 'own');
  });

  test('a rate offered again is one that was a price, also after the same work without one', () {
    final rates = projectRates([_entry('sold', label: 'Design'), _entry('own', label: 'Design', sell: null)]);
    expect([for (final e in rates) e.id], ['sold']);
    expect(projectRates([_entry('own', sell: null)]), isEmpty);
  });

  test('a description that begins like a formula is text in the file', () {
    for (final sign in ['=', '+', '-', '@']) {
      final line = _file(_report([_entry('a', label: '${sign}1+1')])).last;
      expect(line, contains("'${sign}1+1"), reason: sign);
    }
  });

  test('without the right to purchases the file names neither cost nor supplier', () {
    final entries = [_entry('a', costNet: '41.5', supplier: 's-1')];
    final lines = _file(_report(entries, seesCost: false), milestones: false);
    expect(lines[3], 'day,kind,description,person,minutes,quantity,price,net,state');
    expect(lines.join('\n'), isNot(contains('41.5')));
    expect(lines.join('\n'), isNot(contains('s-1')));
    expect(_file(_report(entries)).last, endsWith(',s-1,41.50,'));
  });
}
