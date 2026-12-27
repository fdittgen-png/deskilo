// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours and the margin over all projects of the Demo, by the rules of the server's `kpi_project_hours` and
// `kpi_project_margin` and out of the same entries, invoices and bills as the pages of the projects.
import 'demo_project_documents.dart';
import 'demo_project_invoice.dart' show DemoProjectRow;
import 'demo_project_overview.dart';

/// What the Demo's projects door calls the two figures.
const demoProjectFigureOps = (hours: 'kpi_hours', margin: 'kpi_margin');

/// Whole months `YYYY-MM`, asked on the day [today] of the business.
class DemoProjectMonths {
  const DemoProjectMonths({required this.from, required this.to, required this.today});

  final String from, to, today;

  /// Whether [day], `yyyy-mm-dd`, lies in them.
  bool holds(String day) {
    final month = day.substring(0, 7);
    return month.compareTo(from) >= 0 && month.compareTo(to) <= 0;
  }

  /// Whether [day] lies in them and has come: planned work is neither time worked nor a cost.
  bool worked(String day) => holds(day) && day.compareTo(today) <= 0;

  /// Whether the last of them is over.
  bool get over => to.compareTo(today.substring(0, 7)) < 0;
}

/// The first of two rows that go by [a] and [b], the greater first; of two alike the one whose title comes first.
int _greaterFirst(int a, int b, Object? titleA, Object? titleB) =>
    a != b ? b.compareTo(a) : '$titleA'.compareTo('$titleB');

/// The hours the [entries] of the [projects] say for [months]; [stateOf] says how far an entry is. Work that waits for its
/// review is in no figure, and the suppliers are one line without a name.
DemoProjectRow demoProjectHours(
  List<DemoProjectRow> projects,
  List<DemoProjectRow> entries,
  DemoProjectMonths months, {
  required String? Function(DemoProjectRow entry) stateOf,
}) {
  final work = [
    for (final e in entries)
      if (e['kind'] == 'Time' && e['review'] == null && months.worked(e['day']! as String))
        (
          project: e['project'],
          worker: e['supplier'] == null ? e['worker'] : null,
          external: e['supplier'] != null,
          minutes: e['minutes']! as int,
          billable: stateOf(e) != demoEntryNotBillable,
        ),
  ];
  DemoProjectRow sums(Iterable<({Object? project, Object? worker, bool external, int minutes, bool billable})> of) => {
    'minutes': of.fold<int>(0, (sum, e) => sum + e.minutes),
    'billable_minutes': of.fold<int>(0, (sum, e) => e.billable ? sum + e.minutes : sum),
  };
  final people = {for (final e in work) (worker: e.worker, external: e.external)};
  return {
    ...sums(work),
    'projects': [
      for (final p in projects)
        if (work.any((e) => e.project == p['id']))
          {'project_id': p['id'], 'title': p['title'], ...sums(work.where((e) => e.project == p['id']))},
    ]..sort((a, b) => _greaterFirst(a['minutes']! as int, b['minutes']! as int, a['title'], b['title'])),
    'people': [
      for (final who in people)
        {
          'member_id': who.worker,
          'external': who.external,
          ...sums(work.where((e) => e.worker == who.worker && e.external == who.external)),
        },
    ]..sort((a, b) => _greaterFirst(a['minutes']! as int, b['minutes']! as int, a['member_id'], b['member_id'])),
    'quality': [if (!months.over) 'partial'],
    'reasons': [if (!months.over) 'period_not_over'],
  };
}

/// The sales, the cost and the margin of the projects whose [books] are given, for [months]. While a cost was typed only
/// with VAT there is no margin.
DemoProjectRow demoProjectMargin(
  Iterable<DemoProjectBooks> books,
  DemoProjectMonths months, {
  required int decimals,
  required String currency,
}) {
  final rows = [
    for (final b in books) ?_marginOf(b, months, decimals),
  ]..sort((a, b) => _greaterFirst(a.sales - a.cost, b.sales - b.cost, a.title, b.title));
  int sum(int Function(_Margin m) of) => rows.fold(0, (sum, m) => sum + of(m));
  final withVat = sum((m) => m.withVat), other = sum((m) => m.elsewhere);
  return {
    'currency': currency,
    ..._amounts(sum((m) => m.sales), sum((m) => m.cost), withVat),
    'projects': [
      for (final m in rows)
        {
          'project_id': m.project,
          'title': m.title,
          ..._amounts(m.sales, m.cost, m.withVat),
          'costs_with_vat': m.withVat,
          'other_currency': m.elsewhere,
        },
    ],
    'costs_with_vat': withVat,
    'other_currency': other,
    'quality': [if (other > 0 || !months.over) 'partial', if (withVat > 0) 'unavailable'],
    'reasons': [
      if (withVat > 0) 'costs_with_vat',
      if (other > 0) 'other_currency',
      if (!months.over) 'period_not_over',
    ],
  };
}

typedef _Margin = ({String project, Object? title, int sales, int cost, int withVat, int elsewhere});

/// The three amounts as the server writes them; no margin while [withVat] costs say no amount before VAT.
DemoProjectRow _amounts(int sales, int cost, int withVat) => {
  'sales_minor': '$sales',
  'cost_minor': '$cost',
  'margin_minor': withVat == 0 ? '${sales - cost}' : null,
};

/// What the project of [books] sold and cost in [months]; null when it has nothing in them.
_Margin? _marginOf(DemoProjectBooks books, DemoProjectMonths months, int decimals) {
  final sold = books.salesOn(months.holds), bills = books.billFigures(on: months.holds);
  final spent = [
    for (final e in books.work)
      if (const {'Time', 'Sale', 'Purchase'}.contains(e['kind']) &&
          (e['cost'] != null || e['cost_net'] != null) &&
          months.worked(e['day']! as String))
        e,
  ];
  final m = (
    project: books.project,
    title: books.row['title'],
    sales: sold.net,
    cost: spent.fold<int>(bills.net, (sum, e) => sum + demoProjectAmount(e, 'cost_net', decimals)),
    withVat: spent.where((e) => e['cost'] != null).length + bills.withVat,
    elsewhere: sold.elsewhere + bills.elsewhere,
  );
  final nothing = m.sales == 0 && m.cost == 0 && m.withVat == 0 && m.elsewhere == 0;
  return nothing && spent.isEmpty ? null : m;
}
