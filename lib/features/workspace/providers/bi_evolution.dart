// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The evolution line of one analysis: which shared read answers it, and how its points are taken from the answers.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/bi_analysis.dart';
import '../domain/bi_batch.dart';
import '../domain/bi_modules.dart';
import '../domain/bi_query.dart';
import '../domain/bi_result.dart';
import '../domain/bi_windowed_figure.dart';
import '../domain/kpi_classes.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_session_sales.dart';
import 'bi_fresh_read.dart';
import 'bi_providers.dart';
import 'bi_session_reader.dart';
import 'bi_session_sales_reader.dart';
import 'bi_windowed_reader.dart';

/// The answers of module [moduleId] for the [count] periods ending at [end], oldest first, from the read its cards share.
Future<List<BiBatchEntry>> biSeriesEntries(
  Ref ref,
  String workspaceId,
  String moduleId,
  BiPeriod end,
  int count,
  BiFigureFilter? filter,
) {
  if (heldKpiIds.contains(moduleId)) {
    final read = biSessionsSeriesProvider(workspaceId, end, count, filter);
    return biFreshRead(ref, read, read.future);
  }
  if (isSessionSalesKpi(moduleId)) {
    final read = biSessionSalesSeriesProvider(workspaceId, end, count, filter);
    return biFreshRead(ref, read, read.future);
  }
  if (BiWindowedFigure.ofModule(moduleId) case final figure?) {
    final read = biWindowedSeriesProvider(workspaceId, figure, end, count);
    return biFreshRead(ref, read, read.future);
  }
  return biReadSeries(
    ref,
    workspaceId,
    end,
    count,
    (key, p) => BiBatchRequest.capacity(key: key, from: biInterval(p).from, to: biInterval(p).to),
  );
}

/// The series of [module] out of [entries], one per period up to [end], at [now]. A period without an answer is a gap.
/// The amounts of the classes have a line in every currency.
BiSeries biSeriesOf(List<BiBatchEntry> entries, BiModule module, BiPeriod end, DateTime now) {
  List<BiSeriesPoint> points(String currency) => [
    for (final (i, e) in entries.indexed) _point(e, module, end.shift(i - entries.length + 1), currency, now),
  ];
  final sales = [for (final e in entries) if (e.figure case final SessionSalesKpi k) ...k.currencies];
  // The newest answer's currency is the series': a month booked in another one is a gap, not a converted amount.
  final own = entries
      .map((e) => switch (e.figure) {
        final SessionSalesKpi k => k.currencies.firstOrNull?.currency ?? '',
        _ => _financeOf(e)?.currency ?? '',
      })
      .lastWhere((c) => c.isNotEmpty, orElse: () => '');
  return BiSeries(points(own), {for (final c in {for (final s in sales) s.currency}) c: points(c)});
}

/// The point of [module] that [e] answers for [period], in [currency].
BiSeriesPoint _point(BiBatchEntry e, BiModule module, BiPeriod period, String currency, DateTime now) {
  final measure = switch (e.seatCapacity) {
    final seats? => biSeatMeasure(seats),
    null => windowedMeasure(_financeOf(e) ?? e.figure, module.id, currency: currency),
  };
  if (measure == null) return BiSeriesPoint(period: period);
  final finance = _financeOf(e);
  return BiSeriesPoint(
    period: period,
    value: measure.value(module.aggregation),
    standing: _standingOf(period, measure, now),
    sameDays: finance == null ? null : biFinanceSameDays(finance, module.id),
  );
}

/// What the figure [measure] of [period] stands on at [now]. A period runs until the business's own midnight after its last
/// day, or for as long as the server says so; one that is over and that the server could not cover is not "running".
BiStanding _standingOf(BiPeriod period, BiMeasure measure, DateTime now) =>
    biInterval(period).to.isAfter(now) || measure.reasons.contains('period_not_over')
    ? BiStanding.running
    : measure.quality.any((q) => q == KpiQuality.partial || q == KpiQuality.stale)
    ? BiStanding.incomplete
    : BiStanding.whole;

/// The finance summary [e] answers, asked alone or as the function's whole
/// answer.
FinanceSummaryKpi? _financeOf(BiBatchEntry e) => switch (e.figure) {
  final FinanceSummaryKpi k => k,
  _ => e.financeSummary,
};
