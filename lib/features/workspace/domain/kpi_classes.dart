// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of a business that gives classes, on the KPI contract. Two of today:
//
//   * sessions.places_booked_ahead: the places taken of the classes of the coming days, of the places those classes
//     have (`kpi_class_places`), counted as the class card counts them;
//   * sessions.passes_ending: the running passes with few classes or few days left (`kpi_passes_ending`).
//
// and five of the classes held in an exact period (`kpi_sessions`), typed in kpi_sessions.dart:
//
//   * sessions.fill_rate: the places taken of the places offered;
//   * sessions.attendance: who came of those whose attendance is marked;
//   * sessions.no_shows, sessions.late_cancellations, sessions.waiting_length: how many people did not come, cancelled
//     late with nobody taking the place, and still waited at the start.
//
// Each asks for the right that opens its list. How many days are "coming" and when a pass is "ending" is the server's:
// every answer carries the numbers. Pure Dart: no Flutter, no l10n.
library;

import 'kpi_contract.dart';
import 'kpi_session_sales.dart';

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

/// The metric ids of the five figures on the classes held.
const fillRateKpiId = 'sessions.fill_rate';
const attendanceKpiId = 'sessions.attendance';
const noShowsKpiId = 'sessions.no_shows';
const lateCancellationsKpiId = 'sessions.late_cancellations';
const waitingLengthKpiId = 'sessions.waiting_length';

/// The five figures one answer of `kpi_sessions` holds, in the order of their cards.
const heldKpiIds = [fillRateKpiId, attendanceKpiId, noShowsKpiId, lateCancellationsKpiId, waitingLengthKpiId];

/// Which classes a period holds: the same for the five figures.
const _heldTimeBasis =
    'the start of the class within [from, to), an exact interval; days of the week and hours by the clock of the '
    'business. Only classes that are over: one called off, a draft and an appointment are none';

/// What the five figures may be cut and filtered by. `practitioner` also asks for viewPersonalData.
const _heldDimensions = ['service', 'room', 'weekday', 'hour', 'practitioner'];

/// How many different customers a teacher needs in the period before the teacher's own figure is answered.
const _heldMinCohort = 5;

/// How full the classes were: the places taken of the places offered.
const _fillRateKpi = KpiDefinition(
  id: fillRateKpiId,
  version: 1,
  unit: 'percent',
  timeBasis: _heldTimeBasis,
  dateBasis: KpiDateBasis.sessionTime,
  coverage: KpiCoverage.recordedHistory,
  dimensions: _heldDimensions,
  numerator: 'places_taken',
  denominator: 'places_offered',
  aggregation: KpiAggregation.ratioOfSums,
  permissions: ['viewAnalytics', 'viewRoster'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['classes'],
  minCohort: _heldMinCohort,
);

/// Who came, of the people whose attendance is marked.
const _attendanceKpi = KpiDefinition(
  id: attendanceKpiId,
  version: 1,
  unit: 'percent',
  timeBasis: _heldTimeBasis,
  dateBasis: KpiDateBasis.sessionTime,
  coverage: KpiCoverage.recordedHistory,
  dimensions: _heldDimensions,
  numerator: 'came',
  denominator: 'came_or_not',
  aggregation: KpiAggregation.ratioOfSums,
  permissions: ['viewAnalytics', 'viewRoster'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['classes', 'attendance'],
  minCohort: _heldMinCohort,
);

/// How many people held a place and did not come.
const _noShowsKpi = KpiDefinition(
  id: noShowsKpiId,
  version: 1,
  unit: 'count',
  timeBasis: _heldTimeBasis,
  dateBasis: KpiDateBasis.sessionTime,
  coverage: KpiCoverage.recordedHistory,
  dimensions: _heldDimensions,
  numerator: 'did_not_come',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: ['viewAnalytics', 'viewRoster'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['classes', 'attendance'],
  minCohort: _heldMinCohort,
);

/// How many people cancelled late and left a place nobody took.
const _lateCancellationsKpi = KpiDefinition(
  id: lateCancellationsKpiId,
  version: 1,
  unit: 'count',
  timeBasis: _heldTimeBasis,
  dateBasis: KpiDateBasis.sessionTime,
  coverage: KpiCoverage.recordedHistory,
  dimensions: _heldDimensions,
  numerator: 'late_cancellations_not_refilled',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: ['viewAnalytics', 'viewRoster'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['classes'],
  minCohort: _heldMinCohort,
);

/// How many people still stood on a waiting list when the class began.
const _waitingLengthKpi = KpiDefinition(
  id: waitingLengthKpiId,
  version: 1,
  unit: 'count',
  timeBasis: _heldTimeBasis,
  dateBasis: KpiDateBasis.sessionTime,
  coverage: KpiCoverage.recordedHistory,
  dimensions: _heldDimensions,
  numerator: 'waiting_at_start',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: ['viewAnalytics', 'viewRoster'],
  disclosure: KpiDisclosure.aggregateOperational,
  prerequisites: ['classes', 'waiting list'],
  minCohort: _heldMinCohort,
);

/// The figures on classes, in catalogue order.
const classKpis = <KpiDefinition>[
  _classPlacesKpi,
  _passesEndingKpi,
  _fillRateKpi,
  _attendanceKpi,
  _noShowsKpi,
  _lateCancellationsKpi,
  _waitingLengthKpi,
  ...sessionSalesKpis,
];
