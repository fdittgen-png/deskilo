// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2583 — the overview's own figures, on the KPI contract (#1918): current
// state, read now, never a history the source does not keep.
//
//   * people.active_memberships_current — the active people with a plan
//     above 0 or a running membership of the studio, each once; the active
//     people are a line of their own beside it;
//   * sales.overdue_receivables — what members still owe on issued
//     invoices past their proven due date, by the dunning rules themselves
//     (credits, part payments and write-offs taken off); an invoice whose
//     due date is unknown, or that is on hold, is counted apart, never in
//     the overdue figure;
//   * operations.pending_actions_current — what waits on a decision of the
//     space now: the requests its validators have not decided and the
//     people asking to join (the space's, not one person's own list).
//
// The SERVER computes them (`kpi_memberships_current`,
// `kpi_overdue_receivables`, 0536; `kpi_pending_actions_current`). Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'kpi_classes.dart';
import 'kpi_contract.dart';
import 'kpi_first_figures.dart';

export 'kpi_classes.dart';
export 'kpi_first_figures.dart';

/// The module id of the active memberships.
const activeMembershipsKpiId = 'people.active_memberships_current';

/// The first version of the memberships that counts memberships; an answer of an earlier one counts the active people.
const _membershipsCountedFrom = 2;

const _activeMembershipsKpi = KpiDefinition(
  id: activeMembershipsKpiId,
  version: _membershipsCountedFrom,
  unit: 'count',
  timeBasis:
      'now: the active people with a plan above 0 or a running membership of '
      'the studio, each once; a past period has no recorded count',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'active_memberships',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['members'],
  minCohort: null,
);

const _overdueReceivablesKpi = KpiDefinition(
  id: 'sales.overdue_receivables',
  version: 1,
  unit: 'currency_minor',
  timeBasis:
      'now: issued invoices past their proven due date, what is still '
      'collectible under the dunning rules; unknown due dates and holds '
      'apart',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'overdue_minor',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'viewFinances'],
  disclosure: KpiDisclosure.financial,
  prerequisites: ['invoicing', 'the workspace currency'],
  minCohort: null,
);

const _pendingActionsKpi = KpiDefinition(
  id: 'operations.pending_actions_current',
  version: 1,
  unit: 'count',
  timeBasis:
      'now: the requests awaiting a validator\'s decision and the people '
      'asking to join; a past period has no recorded count',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'pending_actions',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['members', 'validation policies'],
  minCohort: null,
);

/// The overview's figures, in catalogue order.
const overviewKpis = <KpiDefinition>[
  _activeMembershipsKpi,
  _overdueReceivablesKpi,
  _pendingActionsKpi,
  ...classKpis,
];

/// One currency's part of an amount: several currencies stand beside each other and are never added.
typedef OverviewAmount = ({String currency, int minor});

/// One current-state figure as the server returned it: a count, or an
/// amount in minor units with its count; null when unknown.
class OverviewFigure {
  const OverviewFigure({
    required this.value,
    required this.count,
    required this.currency,
    required this.quality,
    required this.reasons,
    required this.computedAt,
    this.unknownDueCount = 0,
    this.heldCount = 0,
    this.people,
    this.places,
    this.days,
    this.maxSessions,
    this.maxDays,
    this.amounts = const [],
  });

  final int? value;

  /// How many items the value is made of (invoices, memberships).
  final int count;
  final String currency;

  /// Overdue receivables only: invoices with no proven due date, and
  /// invoices on hold, counted apart and not in [value].
  final int unknownDueCount;
  final int heldCount;

  /// Active memberships only: the active people of the business.
  final int? people;

  /// Places booked only: the places the classes have, and how many days they are taken from, today included.
  final int? places;
  final int? days;

  /// Passes ending only: with at most how many classes, or how many days left, a pass counts.
  final int? maxSessions;
  final int? maxDays;

  /// An amount of today: one per currency; empty for a count.
  final List<OverviewAmount> amounts;

  /// Whether the answer is one amount in each of several currencies, so that [value] is null and still nothing is
  /// missing.
  bool get severalCurrencies => amounts.length > 1;
  final Set<KpiQuality> quality;
  final List<String> reasons;
  final DateTime computedAt;
}

/// Parses one current-state figure; an amount that cannot travel exactly is
/// unknown. A server that still answers the memberships by their first
/// version counts the active people: that number is shown as the people, and
/// the memberships are unknown (`older_server`).
OverviewFigure overviewFigureFromJson(Map<String, Object?> json) {
  final r = JsonReader(json, context: 'kpi_overview');
  final raw = r.raw('value');
  final read = raw is int ? raw : exactMinor(raw);
  final inexact = raw != null && read == null;
  final peopleOnly =
      r.stringOr('kpi') == activeMembershipsKpiId && (r.intOrNull('version') ?? 1) < _membershipsCountedFrom;
  final value = peopleOnly ? null : read;
  return OverviewFigure(
    value: value,
    count: r.integer('count'),
    currency: r.stringOr('currency'),
    unknownDueCount: r.intOrNull('unknown_due_count') ?? 0,
    heldCount: r.intOrNull('held_count') ?? 0,
    people: peopleOnly ? read : r.intOrNull('people'),
    places: r.intOrNull('places'),
    days: r.intOrNull('days'),
    maxSessions: r.intOrNull('max_sessions'),
    maxDays: r.intOrNull('max_days'),
    amounts: [for (final a in r.listOrAbsent('amounts')) ?_amountOf(a)],
    quality: {
      for (final q in r.strings('quality'))
        kpiQualityOf(q) ?? KpiQuality.unavailable,
      if (inexact || value == null) KpiQuality.unavailable,
    },
    reasons: [...r.strings('reasons'), if (inexact) 'amount_not_exact', if (peopleOnly) 'older_server'],
    computedAt: r.dateTime('computed_at'),
  );
}

/// One currency of an answer; null for an amount that cannot travel exactly.
OverviewAmount? _amountOf(Object? raw) {
  final a = JsonReader.of(raw, context: 'kpi_overview amount');
  final minor = exactMinor(a.raw('amount_minor'));
  return minor == null ? null : (currency: a.stringOr('currency'), minor: minor);
}

/// Reads the overview's figures (#2583). Every call is authorized there.
abstract interface class OverviewKpiRepository {
  /// The figure [kpiId] for the whole months [fromMonth, toMonth]: today's
  /// value, said as such for a past period.
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required String fromMonth,
    required String toMonth,
  });
}
