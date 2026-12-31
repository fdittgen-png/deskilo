// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work of a project as a report: the rows a filter keeps and what they come to. The totals follow the overview of the
// project: they count by the day of the work, up to today, and what is planned for later stands apart. So without a filter
// the hours and the sales are those of the overview.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import 'project.dart';
import 'project_rules.dart';
import 'project_work_filter.dart';

/// What some rows of work come to. Amounts are before VAT, in the smallest unit of the business's currency.
class ProjectWorkTotals {
  const ProjectWorkTotals({
    this.minutes = 0,
    this.billableMinutes = 0,
    this.net = 0,
    this.cost,
    this.costsWithVat = 0,
    this.later = 0,
    this.laterMinutes = 0,
    this.laterNet = 0,
  });

  /// What [rows] come to on the day [today]; [seesCost] when the person may read what the work costs.
  factory ProjectWorkTotals.of(
    List<ProjectEntry> rows, {
    required String today,
    required int digits,
    required bool seesCost,
  }) {
    final (done, later) = (<ProjectEntry>[], <ProjectEntry>[]);
    for (final e in rows) {
      (e.day.compareTo(today) > 0 ? later : done).add(e);
    }
    return ProjectWorkTotals(
      minutes: _minutes(done),
      billableMinutes: _minutes(done.where(_billable)),
      net: _net(done, digits),
      cost: !seesCost
          ? null
          : done.fold<int>(0, (sum, e) => sum + (projectEntryCost(e, e.costNet, digits) ?? 0)),
      costsWithVat: seesCost ? done.where((e) => e.costNet == null && e.cost != null).length : 0,
      later: later.length,
      laterMinutes: _minutes(later),
      laterNet: _net(later, digits),
    );
  }

  /// The minutes of the time, and of that part of it somebody is billed for.
  final int minutes, billableMinutes;

  /// What the time and the sales sell for; what nobody is billed for is not in it. Null while the amount before VAT of one is
  /// not known.
  final int? net;

  /// What the work costs; null for a person who may not read it.
  final int? cost;

  /// How many costs were typed with VAT and are in no sum.
  final int costsWithVat;

  /// How many rows have a day after today, with their minutes. They are in none of the other figures.
  final int later, laterMinutes;

  /// What those rows sell for; null while the amount before VAT of one is not known.
  final int? laterNet;

  /// Somebody is billed for [e].
  static bool _billable(ProjectEntry e) => e.state != ProjectEntryState.notBillable;

  /// The minutes of the time among [rows]; an event lasts too, and is no time worked.
  static int _minutes(Iterable<ProjectEntry> rows) =>
      rows.where((e) => e.kind == ProjectKind.time).fold(0, (sum, e) => sum + e.minutes);

  /// What the time and the sales among [rows] sell for; null while the amount of one that has a price is not known.
  static int? _net(Iterable<ProjectEntry> rows, int digits) {
    final sold = rows.where((e) => (e.kind == ProjectKind.time || e.kind == ProjectKind.sale) && _billable(e));
    final amounts = [for (final e in sold) if (e.sell != null) projectEntryNet(e, digits)];
    return amounts.contains(null) ? null : amounts.nonNulls.fold<int>(0, (sum, net) => sum + net);
  }
}

/// What [e] sells for before VAT in the smallest unit of a currency with [digits] decimals; null without a price, and where
/// the VAT is in the price and the server did not say what is left without it.
int? projectEntryNet(ProjectEntry e, int digits) => switch (e.sell) {
  _ when e.sellGross => e.sellNet,
  final price? => projectEntryMinor(e, price, digits),
  null => null,
};

/// What [e] costs at [cost] in the smallest unit of a currency with [digits] decimals; null without one.
int? projectEntryCost(ProjectEntry e, ExactDecimal? cost, int digits) =>
    cost == null ? null : projectEntryMinor(e, cost, digits);

/// The rows of a project's work a filter keeps, with their totals.
class ProjectWorkReport {
  const ProjectWorkReport({
    required this.filter,
    required this.rows,
    required this.totals,
    required this.recorded,
    required this.digits,
    required this.seesCost,
  });

  /// The work among [entries] that [filter] keeps, in the order it came, on the day [today] of the business, whose currency
  /// has [digits] decimals.
  factory ProjectWorkReport.of(
    List<ProjectEntry> entries,
    ProjectWorkFilter filter, {
    required String today,
    required int digits,
    required bool seesCost,
  }) {
    final work = projectWork(entries), rows = work.where(filter.keeps).toList();
    return ProjectWorkReport(
      filter: filter,
      rows: rows,
      totals: ProjectWorkTotals.of(rows, today: today, digits: digits, seesCost: seesCost),
      recorded: work.isNotEmpty,
      digits: digits,
      seesCost: seesCost,
    );
  }

  final ProjectWorkFilter filter;
  final List<ProjectEntry> rows;
  final ProjectWorkTotals totals;

  /// Work was recorded on the project, whether or not the [filter] keeps any of it.
  final bool recorded;

  /// Whether a price among the [rows] has the VAT in it: it then stands in a column of its own.
  bool get pricesWithVat => rows.any((e) => e.sell != null && e.sellGross);

  /// The decimals of the business's currency.
  final int digits;

  /// The person may read what the work costs and who asks for it.
  final bool seesCost;
}
