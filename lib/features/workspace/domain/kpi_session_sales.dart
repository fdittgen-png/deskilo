// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'kpi_contract.dart';
import 'kpi_sessions.dart' show SessionKpiDimension;

/// The metric ids of the three amounts of the classes. They stand beside each other and are never added.
const salesInvoicedKpiId = 'sessions.sales_invoiced';
const salesReceivedKpiId = 'sessions.sales_received';
const sessionsValueKpiId = 'sessions.value';

/// The server function that answers the three.
const sessionSalesFunction = 'kpi_session_sales';

/// Whether a figure on classes is one of the amounts, which another function answers in another shape.
bool isSessionSalesKpi(String metricId) => sessionSalesKpis.any((k) => k.id == metricId);

const _dimensions = ['service', 'room', 'weekday', 'hour', 'practitioner'];
const _permissions = ['viewAnalytics', 'viewFinances'];

/// What was invoiced for classes, less what was credited, on the day of each document.
const _salesInvoicedKpi = KpiDefinition(
  id: salesInvoicedKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis: 'the moment the document was issued within [from, to), an exact interval',
  dateBasis: KpiDateBasis.documentDate,
  coverage: KpiCoverage.currentRecords,
  dimensions: _dimensions,
  numerator: 'invoiced_minor',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: _permissions,
  disclosure: KpiDisclosure.financial,
  prerequisites: ['classes', 'invoices or sales at the counter'],
  minCohort: 5,
);

/// The money matched with those invoices and what was paid at the counter, less the money paid back.
const _salesReceivedKpi = KpiDefinition(
  id: salesReceivedKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis: 'the moment the payment was matched, or paid back, within [from, to), an exact interval',
  dateBasis: KpiDateBasis.paymentMatchedAt,
  coverage: KpiCoverage.currentRecords,
  dimensions: _dimensions,
  numerator: 'received_minor',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: _permissions,
  disclosure: KpiDisclosure.financial,
  prerequisites: ['classes', 'matched payments'],
  minCohort: 5,
);

/// What the classes held were worth: for every place its share of the sale that paid for it.
const _sessionsValueKpi = KpiDefinition(
  id: sessionsValueKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis: 'the start of the class within [from, to), an exact interval; a correction on the day it was written',
  dateBasis: KpiDateBasis.sessionTime,
  coverage: KpiCoverage.recordedHistory,
  dimensions: _dimensions,
  numerator: 'value_minor',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: _permissions,
  disclosure: KpiDisclosure.financial,
  prerequisites: ['classes', 'what paid for each place'],
  minCohort: 5,
);

/// The amounts of the classes, in catalogue order.
const sessionSalesKpis = <KpiDefinition>[_salesInvoicedKpi, _salesReceivedKpi, _sessionsValueKpi];

/// The key of the part that is of no single service, room, day, hour or teacher.
const sessionSalesNotAllocated = 'not_allocated';

/// The three amounts of the whole or of one part, in minor units of one currency.
typedef SessionSalesAmounts = ({int invoiced, int received, int value});

/// The amounts under one service, room, day, hour or teacher; the key `not_allocated` holds what is of no single one.
typedef SessionSalesPart = ({String key, String name, SessionSalesAmounts amounts});

/// The amounts of the classes in one currency. Two currencies are two answers.
class SessionSalesInCurrency {
  /// Holds what the server answered for one currency.
  const SessionSalesInCurrency({
    required this.currency,
    required this.whole,
    required this.notUsedMinor,
    required this.notAllocatedMinor,
    required this.parts,
  });

  final String currency;
  final SessionSalesAmounts whole;

  /// What the classes over by the end of the period left of what was sold in it.
  final int notUsedMinor;

  /// Invoiced for memberships, which have no share per visit.
  final int notAllocatedMinor;
  final List<SessionSalesPart> parts;
}

/// The whole answer of `kpi_session_sales` for one period, one cut and one filter.
class SessionSalesKpi {
  /// Holds what the server answered.
  const SessionSalesKpi({
    required this.cut,
    required this.currencies,
    required this.partsOverlap,
    required this.quality,
    required this.reasons,
    required this.computedAt,
  });

  final SessionKpiDimension? cut;

  /// One entry per currency; none when nothing was sold or used, and none when the group is too small to be shown.
  final List<SessionSalesInCurrency> currencies;

  /// Whether a class of two teachers stands under both: the parts then add up to more than the whole.
  final bool partsOverlap;
  final Set<KpiQuality> quality;

  /// Machine reasons behind [quality] (`nothing_sold`, `worth_open`, …).
  final List<String> reasons;
  final DateTime computedAt;

  /// The amounts in [currency]; null when the answer has none.
  SessionSalesInCurrency? inCurrency(String? currency) => currencies.where((c) => c.currency == currency).firstOrNull;
}

/// Reads the whole answer of `kpi_session_sales`.
SessionSalesKpi sessionSalesAnswerFromJson(Map<String, Object?> json) {
  final r = JsonReader(json, context: 'kpi_session_sales');
  return SessionSalesKpi(
    cut: SessionKpiDimension.values.asNameMap()[r.stringOrNull('cut')],
    // a missing amount refuses the answer: it is never read as 0
    currencies: [
      for (final c in r.listOrAbsent('currencies')) _inCurrency(JsonReader.of(c, context: 'kpi_session_sales currency')),
    ],
    partsOverlap: r.boolOr('parts_overlap', fallback: false),
    quality: {for (final q in r.strings('quality')) kpiQualityOf(q) ?? KpiQuality.unavailable},
    reasons: r.strings('reasons').toList(),
    computedAt: r.dateTime('computed_at'),
  );
}

/// One currency's entry.
SessionSalesInCurrency _inCurrency(JsonReader r) => SessionSalesInCurrency(
  currency: r.string('currency'),
  whole: _amounts(r),
  notUsedMinor: r.integer('not_used_minor'),
  notAllocatedMinor: r.integer('not_allocated_minor'),
  parts: [
    for (final p in r.listOrAbsent('parts').map((p) => JsonReader.of(p, context: 'kpi_session_sales part')))
      (key: p.string('key'), name: p.stringOr('name'), amounts: _amounts(p)),
  ],
);

/// The three amounts, the same shape for the whole and for a part. A refund alone makes them negative.
SessionSalesAmounts _amounts(JsonReader r) =>
    (invoiced: r.integer('invoiced_minor'), received: r.integer('received_minor'), value: r.integer('value_minor'));
