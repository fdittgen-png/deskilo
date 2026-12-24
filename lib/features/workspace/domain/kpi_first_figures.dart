// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures the Overview puts first for a kind of business, on the KPI contract: what customers owe and what the
// business owes, the sales of the counter today, the open quotes, the appointments ahead and the goods to order again.
//
// Each is the number its own list shows, read now, and asks for the right that opens that list. How many days are
// "ahead" is the server's: the answer carries the number. Pure Dart: no Flutter, no l10n.
library;

import 'kpi_contract.dart';

/// The module ids of the six figures.
const openReceivablesKpiId = 'sales.open_receivables';
const counterTodayKpiId = 'sales.counter_today';
const openQuotesKpiId = 'sales.open_quotes';
const openPayablesKpiId = 'purchases.open_payables';
const appointmentsAheadKpiId = 'sessions.appointments_ahead';
const stockBelowMinimumKpiId = 'stock.below_minimum';

const _openReceivablesKpi = KpiDefinition(
  id: openReceivablesKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis:
      'now: every issued invoice, due or not, with what is still due and what waits for its confirmation; what is to be paid back is none',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'amount_minor',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'viewFinances'],
  disclosure: KpiDisclosure.financial,
  prerequisites: ['invoicing'],
  minCohort: null,
);

const _counterTodayKpi = KpiDefinition(
  id: counterTodayKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis:
      'today, by the calendar of the business: the finalised sales of the counter; a correction is none',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'amount_minor',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'viewFinances'],
  disclosure: KpiDisclosure.financial,
  prerequisites: ['counter receipts'],
  minCohort: null,
);

const _openQuotesKpi = KpiDefinition(
  id: openQuotesKpiId,
  version: 1,
  unit: 'count',
  timeBasis:
      'now: the quotes sent, still valid today and not yet answered',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'open_quotes',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'viewFinances'],
  disclosure: KpiDisclosure.financial,
  prerequisites: ['customer quotes'],
  minCohort: null,
);

const _openPayablesKpi = KpiDefinition(
  id: openPayablesKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis:
      'now: what is left of every obligation to a supplier or to a person of the business; a cancelled one is none',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'amount_minor',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'viewFinances'],
  disclosure: KpiDisclosure.financial,
  prerequisites: ['purchases'],
  minCohort: null,
);

const _appointmentsAheadKpi = KpiDefinition(
  id: appointmentsAheadKpiId,
  version: 1,
  unit: 'count',
  timeBasis:
      'today and the days after it, by the calendar of the business: the scheduled appointments that start on them',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'appointments',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'viewRoster'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['appointments'],
  minCohort: null,
);

const _stockBelowMinimumKpi = KpiDefinition(
  id: stockBelowMinimumKpiId,
  version: 1,
  unit: 'count',
  timeBasis:
      'now: the goods at or under the level at which they are ordered again, once per item and site',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'goods',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'viewStock'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['reorder points'],
  minCohort: null,
);

/// The six figures, in catalogue order.
const firstFigureKpis = <KpiDefinition>[
  _openReceivablesKpi,
  _counterTodayKpi,
  _openQuotesKpi,
  _openPayablesKpi,
  _appointmentsAheadKpi,
  _stockBelowMinimumKpi,
];
