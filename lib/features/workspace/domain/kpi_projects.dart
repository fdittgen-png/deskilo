// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server answers about all projects of a business in whole months: the hours worked (`kpi_project_hours`) and what
// their invoices leave over their costs (`kpi_project_margin`). The two ask for different rights, so they are two answers:
// the one on the hours says of no amount that there is one.
//
//   * the time counts by the day of the work, up to today; a supplier's work is one line that names nobody;
//   * an invoice counts whole in its month, a credit note in its own, a cost by the day of the work;
//   * a margin that is null is not known, because a cost was typed only with VAT: it is never read as zero.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'kpi_contract.dart';

/// The metric ids of the two figures over the projects.
const projectHoursKpiId = 'projects.hours', projectMarginKpiId = 'projects.margin';

/// The two figures over the projects, in catalogue order.
const projectKpis = <KpiDefinition>[
  KpiDefinition(
    id: projectHoursKpiId,
    version: 1,
    unit: 'minutes',
    timeBasis:
        'the time posted on projects by the day of the work, in whole months '
        '[from, to] and up to today; time that waits for its review is left out',
    dateBasis: KpiDateBasis.workDay,
    coverage: KpiCoverage.currentRecords,
    dimensions: [],
    numerator: 'minutes',
    denominator: '',
    aggregation: KpiAggregation.sum,
    permissions: ['viewAnalytics', 'issueInvoices'],
    disclosure: KpiDisclosure.aggregateOperational,
    prerequisites: ['projects', 'time posted on them'],
    minCohort: null,
  ),
  KpiDefinition(
    id: projectMarginKpiId,
    version: 1,
    unit: 'currency_minor',
    timeBasis:
        'the invoices of projects by their month, less their credit notes, '
        'minus the costs of the work by its day, in whole months [from, to]; '
        'all before VAT',
    dateBasis: KpiDateBasis.invoiceMonthAndWorkDay,
    coverage: KpiCoverage.currentRecords,
    dimensions: [],
    numerator: 'margin_minor',
    denominator: '',
    aggregation: KpiAggregation.sum,
    permissions: ['viewAnalytics', 'viewFinances', 'issueInvoices', 'managePurchases'],
    disclosure: KpiDisclosure.financial,
    prerequisites: ['projects', 'their invoices and costs', 'the workspace currency'],
    minCohort: null,
  ),
];

/// The time posted on one project, and the part of it that is billed for.
typedef ProjectHours = ({String projectId, String title, int minutes, int billableMinutes});

/// The time one person posted; [external] is the work of all suppliers together, which names nobody.
typedef PersonHours = ({String? memberId, bool external, int minutes, int billableMinutes});

/// What one project sold and cost; the margin is null while [costsWithVat] costs do not say their amount before VAT.
typedef ProjectMargin = ({
  String projectId,
  String title,
  int? salesMinor,
  int? costMinor,
  int? marginMinor,
  int costsWithVat,
  int otherCurrency,
});

/// The hours over all projects, by project and by person.
class ProjectHoursKpi {
  const ProjectHoursKpi({
    required this.fromMonth,
    required this.toMonth,
    required this.minutes,
    required this.billableMinutes,
    required this.projects,
    required this.people,
    required this.quality,
    required this.reasons,
    required this.computedAt,
  });

  /// The whole months the answer is for, `YYYY-MM`.
  final String fromMonth, toMonth;

  /// All of the time, and the part of it that is billed for.
  final int minutes, billableMinutes;
  final List<ProjectHours> projects;
  final List<PersonHours> people;
  final Set<KpiQuality> quality;
  final List<String> reasons;
  final DateTime computedAt;
}

/// The sales, the cost and the margin over all projects, and by project.
class ProjectMarginKpi {
  const ProjectMarginKpi({
    required this.fromMonth,
    required this.toMonth,
    required this.currency,
    required this.salesMinor,
    required this.costMinor,
    required this.marginMinor,
    required this.projects,
    required this.costsWithVat,
    required this.otherCurrency,
    required this.quality,
    required this.reasons,
    required this.computedAt,
  });

  /// The whole months the answer is for, `YYYY-MM`.
  final String fromMonth, toMonth;
  final String currency;

  /// Before VAT, in minor units of [currency]; null is not known, never zero.
  final int? salesMinor, costMinor, marginMinor;
  final List<ProjectMargin> projects;

  /// How many costs stand in no sum because they were typed only with VAT.
  final int costsWithVat;

  /// How many documents stand in no sum because they are in another currency.
  final int otherCurrency;
  final Set<KpiQuality> quality;
  final List<String> reasons;
  final DateTime computedAt;
}

/// The count or the minutes under [key]; one below zero is no answer.
int _count(JsonReader r, String key) {
  final n = r.integer(key);
  if (n < 0) throw FormatException('Invalid count $key');
  return n;
}

/// What the answer says of its own quality; a word this app does not know leaves the figure unknown.
Set<KpiQuality> _qualityOf(JsonReader r) => {
  for (final q in r.strings('quality')) kpiQualityOf(q) ?? KpiQuality.unavailable,
};

/// Reads the answer of `kpi_project_hours`. An answer without its lists or its sums is refused, not read as empty.
ProjectHoursKpi projectHoursFromJson(Map<String, Object?> json) {
  final r = JsonReader(json, context: 'kpi_project_hours')
    ..requiredList('projects')
    ..requiredList('people');
  return ProjectHoursKpi(
    fromMonth: r.string('from'),
    toMonth: r.string('to'),
    minutes: _count(r, 'minutes'),
    billableMinutes: _count(r, 'billable_minutes'),
    projects: r.objects(
      'projects',
      (row) => (
        projectId: row.string('project_id'),
        title: row.stringOr('title'),
        minutes: _count(row, 'minutes'),
        billableMinutes: _count(row, 'billable_minutes'),
      ),
    ),
    people: r.objects(
      'people',
      (row) => (
        memberId: row.stringOrNull('member_id'),
        external: row.boolOr('external', fallback: false),
        minutes: _count(row, 'minutes'),
        billableMinutes: _count(row, 'billable_minutes'),
      ),
    ),
    quality: _qualityOf(r),
    reasons: r.strings('reasons'),
    computedAt: r.dateTime('computed_at'),
  );
}

/// Reads the answer of `kpi_project_margin`. An amount that cannot travel exactly makes the figure unknown
/// (`amount_not_exact`), never a rounded number.
ProjectMarginKpi projectMarginFromJson(Map<String, Object?> json) {
  final r = JsonReader(json, context: 'kpi_project_margin')..requiredList('projects');
  var inexact = false;
  // the server leaves an amount out on purpose; only one that is there and cannot be read is inexact
  int? minor(JsonReader row, String key) {
    final raw = row.raw(key);
    final value = exactMinor(raw);
    if (raw != null && value == null) inexact = true;
    return value;
  }

  final projects = r.objects(
    'projects',
    (row) => (
      projectId: row.string('project_id'),
      title: row.stringOr('title'),
      salesMinor: minor(row, 'sales_minor'),
      costMinor: minor(row, 'cost_minor'),
      marginMinor: minor(row, 'margin_minor'),
      costsWithVat: _count(row, 'costs_with_vat'),
      otherCurrency: _count(row, 'other_currency'),
    ),
  );
  final sales = minor(r, 'sales_minor'), cost = minor(r, 'cost_minor'), margin = minor(r, 'margin_minor');
  final currency = r.stringOr('currency');
  return ProjectMarginKpi(
    fromMonth: r.string('from'),
    toMonth: r.string('to'),
    currency: currency,
    salesMinor: sales,
    costMinor: cost,
    marginMinor: margin,
    projects: projects,
    costsWithVat: _count(r, 'costs_with_vat'),
    otherCurrency: _count(r, 'other_currency'),
    quality: {..._qualityOf(r), if (inexact || currency.isEmpty) KpiQuality.unavailable},
    reasons: [...r.strings('reasons'), if (inexact) 'amount_not_exact'],
    computedAt: r.dateTime('computed_at'),
  );
}

/// Reads the two figures over the projects for the whole months from `fromMonth` to `toMonth` (`YYYY-MM`). The server
/// decides on each by its own rights.
abstract interface class ProjectKpiRepository {
  /// The hours worked.
  Future<ProjectHoursKpi> hours(String workspaceId, {required String fromMonth, required String toMonth});

  /// The sales, the costs and what is left.
  Future<ProjectMarginKpi> margin(String workspaceId, {required String fromMonth, required String toMonth});
}
