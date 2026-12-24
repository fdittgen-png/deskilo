// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two figures of a business that gives classes, on the KPI contract:
//
//   * sessions.places_booked_ahead: the places taken of the classes of the coming days, of the places those classes
//     have (`kpi_class_places`), counted as the class card counts them;
//   * sessions.passes_ending: the running passes with few classes or few days left (`kpi_passes_ending`).
//
// Each asks for the right that opens its list. How many days are "coming" and when a pass is "ending" is the server's:
// every answer carries the numbers. Pure Dart: no Flutter, no l10n.
library;

import 'kpi_contract.dart';

/// The module ids of the two figures on classes.
const classPlacesKpiId = 'sessions.places_booked_ahead';
const passesEndingKpiId = 'sessions.passes_ending';

const _classPlacesKpi = KpiDefinition(
  id: classPlacesKpiId,
  version: 1,
  unit: 'count',
  timeBasis:
      'today and the days after it, by the calendar of the business: the scheduled classes that start on them; '
      'cancelled classes and appointments are none',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'places_taken',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'viewRoster'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['classes'],
  minCohort: null,
);

const _passesEndingKpi = KpiDefinition(
  id: passesEndingKpiId,
  version: 1,
  unit: 'count',
  timeBasis:
      'today: the running passes with few classes or few days left; one used up, over, frozen or not yet begun is none',
  dateBasis: KpiDateBasis.currentState,
  coverage: KpiCoverage.currentStateOnly,
  dimensions: [],
  numerator: 'passes_ending',
  denominator: '',
  aggregation: KpiAggregation.lastAtCutoff,
  permissions: ['viewAnalytics', 'manageServices'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['class passes'],
  minCohort: null,
);

/// The figures on classes, in catalogue order.
const classKpis = <KpiDefinition>[_classPlacesKpi, _passesEndingKpi];
