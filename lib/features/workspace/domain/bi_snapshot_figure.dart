// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One figure of an export, and how it is read out of the server's answer. Pure Dart.
library;

import 'bi_batch.dart';
import 'bi_query.dart';
import 'bi_result.dart';
import 'kpi_contract.dart';
import 'kpi_session_sales.dart';
import 'kpi_sessions.dart';
import 'session_measure.dart';
import 'session_sales_measure.dart';

/// One figure of the snapshot, exactly as the server gave it.
class BiSnapshotFigure {
  const BiSnapshotFigure({
    required this.metric,
    required this.period,
    required this.measure,
    this.currency = '',
    this.failure,
    this.withheld = false,
  });

  final KpiDefinition metric;
  final BiPeriod period;

  /// Numerator, denominator, quality and reasons; [value] derives from it
  /// by the metric's own aggregation, exactly as the dashboard does.
  final BiMeasure measure;

  /// The currency of an amount ('' for a ratio).
  final String currency;

  /// The SQLSTATE (or `incompatible`) of a figure the server could not
  /// give; its value is null, never 0.
  final String? failure;

  /// The server gives no figure of so few customers: there is no number, only
  /// the public words for it.
  final bool withheld;

  /// What the value is made of, for a copy to write: null for a failed and a
  /// withheld figure, and for one of the classes where there is none.
  BiMeasure? get basis => failure != null || none ? null : measure;

  /// The classes have no such figure here, or it is withheld: a dash and the
  /// reason a reader may know, which is not "unknown" and never 0.
  bool get none =>
      withheld ||
      (failure == null && value == null && (measure.detail is SessionMeasure || measure.detail is SessionSalesMeasure));

  /// The parts of the amount invoiced for classes that no class has used, in
  /// its own currency; null for every other figure, which has no such part.
  ({int notUsed, int notAllocated})? get beside => switch (measure.detail) {
    SessionSalesMeasure(whole: final whole?) when metric.id == salesInvoicedKpiId => (
      notUsed: whole.notUsedMinor,
      notAllocated: whole.notAllocatedMinor,
    ),
    _ => null,
  };

  num? get value => failure != null ? null : measure.value(metric.aggregation);

  /// Measured but qualified: part of the period not covered, or stale.
  bool get qualified =>
      measure.quality.contains(KpiQuality.partial) ||
      measure.quality.contains(KpiQuality.stale);
}

/// The figures of [metricId] over [p] in the answer [e]: one, or one for each
/// currency of an amount of the classes, which are never added.
List<BiSnapshotFigure> biSnapshotFigures(BiBatchEntry e, String metricId, BiPeriod p) => switch (e.figure) {
  final SessionSalesKpi sales => [
    for (final c in sales.currencies.isEmpty ? const [null] : sales.currencies)
      BiSnapshotFigure(
        metric: kpiDefinitionOf(metricId)!,
        period: p,
        measure: sessionSalesMeasure(sales, c, c?.whole, metricId),
        currency: c?.currency ?? '',
        withheld: c == null && sales.reasons.contains('group_too_small'),
      ),
  ],
  _ => [_figure(e, metricId, p)],
};

/// The one figure [metricId] over [p] in the answer [e].
BiSnapshotFigure _figure(BiBatchEntry e, String metricId, BiPeriod p) {
  final metric = kpiDefinitionOf(metricId)!;
  if (e.figure case final SessionsHeldKpi held) {
    return BiSnapshotFigure(
      metric: metric,
      period: p,
      measure: sessionMeasure(held, held.whole, metricId),
      withheld: held.whole == null,
    );
  }
  final seat = e.seatCapacity;
  final money = e.financeSummary;
  if (seat != null) {
    return BiSnapshotFigure(
      metric: metric,
      period: p,
      measure: biSeatMeasure(seat),
    );
  }
  if (money != null) {
    return BiSnapshotFigure(
      metric: metric,
      period: p,
      measure: biFinanceMeasure(money, metricId),
      currency: money.currency,
    );
  }
  return BiSnapshotFigure(
    metric: metric,
    period: p,
    measure: const BiMeasure(numerator: 0, quality: {KpiQuality.unavailable}),
    failure: e.code ?? 'unavailable',
  );
}
