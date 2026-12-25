// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2578 (C1) — many KPI figures in one read. A card asked the server one
// figure per period and per group; the batch asks them together, on one
// snapshot, and answers each on its own: one that fails does not blank the
// others, and a refusal of the reader refuses the lot (KpiForbidden).
//
// Pure Dart.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import '../../../core/codes/pg_code.dart';
import 'bi_windowed_figure.dart';
import 'kpi_classes.dart';
import 'kpi_contract.dart';
import 'kpi_not_here.dart';
import 'kpi_session_sales.dart';
import 'kpi_sessions.dart';

/// One figure asked for. A capacity figure has a window `[from, to)` and an
/// optional level; a finance figure has whole months, both inclusive; the
/// classes held have a window and may be cut and filtered.
class BiBatchRequest {
  const BiBatchRequest.capacity({
    required this.key,
    required DateTime this.from,
    required DateTime this.to,
    this.levelId,
  }) : metricId = 'capacity.seat_utilisation',
       figure = null,
       sessions = null,
       fromMonth = null,
       toMonth = null;

  const BiBatchRequest.finance({
    required this.key,
    required this.metricId,
    required String this.fromMonth,
    required String this.toMonth,
  }) : figure = null,
       sessions = null,
       from = null,
       to = null,
       levelId = null;

  /// The whole answer of one server function over whole months, for every
  /// module drawn from it.
  BiBatchRequest.windowed({
    required this.key,
    required BiWindowedFigure this.figure,
    required String this.fromMonth,
    required String this.toMonth,
  }) : metricId = figure.metricId,
       from = null,
       to = null,
       levelId = null,
       sessions = null;

  /// The five figures of the classes that start in `[from, to)`, in one answer. [metricId] is the one of them it is
  /// asked under: the export of a saved report may only name a figure the report holds.
  const BiBatchRequest.sessions({
    required this.key,
    required DateTime this.from,
    required DateTime this.to,
    this.metricId = fillRateKpiId,
    SessionKpiQuery query = const SessionKpiQuery(),
  }) : sessions = query,
       figure = null,
       levelId = null,
       fromMonth = null,
       toMonth = null;

  /// The three amounts of the classes in `[from, to)`, in one answer per currency, asked under any one of them.
  const BiBatchRequest.sessionSales({
    required this.key,
    required DateTime this.from,
    required DateTime this.to,
    this.metricId = sessionsValueKpiId,
    SessionKpiQuery query = const SessionKpiQuery(),
  }) : sessions = query,
       figure = null,
       levelId = null,
       fromMonth = null,
       toMonth = null;

  const BiBatchRequest._(
    this.key,
    this.metricId,
    this.figure,
    this.sessions,
    this.from,
    this.to,
    this.levelId,
    this.fromMonth,
    this.toMonth,
  );

  /// The caller's own handle, echoed in the answer.
  final String key;
  final String metricId;

  /// The function asked for its whole answer; null for one metric's figure.
  final BiWindowedFigure? figure;

  /// How the classes held are cut and filtered; null for every other figure.
  final SessionKpiQuery? sessions;
  final DateTime? from;
  final DateTime? to;
  final String? levelId;
  final String? fromMonth;
  final String? toMonth;

  /// What is asked, without the caller's handle: two requests with the same
  /// identity are the same figure (#2578 coordinator).
  String get identity => [
    metricId,
    from?.toUtc().toIso8601String(),
    to?.toUtc().toIso8601String(),
    levelId,
    fromMonth,
    toMonth,
    // The whole answer of a function is not the answer of one of its metrics.
    ?figure?.function,
    ?sessions?.identity,
  ].join('|');

  /// The same question under another handle.
  BiBatchRequest withKey(String other) => BiBatchRequest._(
    other,
    metricId,
    figure,
    sessions,
    from,
    to,
    levelId,
    fromMonth,
    toMonth,
  );

  Map<String, Object?> toJson() => {
    'request_key': key,
    'metric_id': metricId,
    // Naming the function says this client can read its whole answer. The
    // server answers a metric without it as it always did, so an older app
    // is never handed an answer it would misread.
    if (figure case final f?) 'function': f.function,
    if (sessions case final s?) ...{'function': isSessionSalesKpi(metricId) ? sessionSalesFunction : SessionKpiQuery.function, ...s.toJson()},
    // The version this client reads; the server answers its own beside it.
    if (kpiDefinitionOf(metricId) case final d?) 'metric_version': d.version,
    if (from != null) 'from': from!.toUtc().toIso8601String(),
    if (to != null) 'to': to!.toUtc().toIso8601String(),
    if (levelId != null) 'level_id': levelId,
    if (fromMonth != null) 'from_month': fromMonth,
    if (toMonth != null) 'to_month': toMonth,
  };
}

/// The answer to one request: the figure, or why it could not be given.
class BiBatchEntry {
  const BiBatchEntry.seat(this.key, SeatCapacityKpi this.seatCapacity)
    : financeSummary = null,
      figure = null,
      code = null,
      message = null;

  const BiBatchEntry.finance(this.key, FinanceSummaryKpi this.financeSummary)
    : seatCapacity = null,
      figure = null,
      code = null,
      message = null;

  /// The whole answer of a windowed figure, typed as its single read is, or of the classes held.
  const BiBatchEntry.windowed(this.key, Object this.figure)
    : seatCapacity = null,
      financeSummary = null,
      code = null,
      message = null;

  const BiBatchEntry.failed(this.key, {this.code, this.message})
    : seatCapacity = null,
      financeSummary = null,
      figure = null;

  const BiBatchEntry._(
    this.key,
    this.seatCapacity,
    this.financeSummary,
    this.figure,
    this.code,
    this.message,
  );

  final String key;
  final SeatCapacityKpi? seatCapacity;
  final FinanceSummaryKpi? financeSummary;

  /// What a [BiBatchRequest.windowed] or a [BiBatchRequest.sessions] was answered with.
  final Object? figure;

  /// The SQLSTATE of the failure (`22023` bad request, `0A000` unsupported).
  final String? code;
  final String? message;

  bool get ok => seatCapacity != null || financeSummary != null || figure != null;

  /// The same answer under another caller's handle.
  BiBatchEntry withKey(String other) => BiBatchEntry._(
    other,
    seatCapacity,
    financeSummary,
    figure,
    code,
    message,
  );

  /// The failure the single-figure read would have thrown.
  KpiUnavailable toError() => switch (code) {
    incompatibleCode => const KpiIncompatible(),
    PgCode.featureNotSupported => const KpiNotHere(),
    _ => KpiUnavailable(message ?? code ?? 'unavailable'),
  };

  /// The [code] of an answer about another metric than this client knows.
  static const incompatibleCode = 'incompatible';
}

/// The descriptor fields an answer names, against this client's metric:
/// a field the server leaves out is not a disagreement (a server before
/// the descriptors echoed only the version).
bool _sameMetric(KpiDefinition? d, Map<String, Object?> raw) {
  if (d == null) return false;
  final mine = <String, Object>{
    'metric_version': d.version,
    'unit': d.unit,
    'date_basis': d.dateBasis.wire,
    'coverage': d.coverage.wire,
  };
  return mine.entries.every(
    (e) => !raw.containsKey(e.key) || raw[e.key] == e.value,
  );
}

/// One answer of `bi_query_batch_v1` for [request], typed. Missing, failed
/// or about another version, unit, date basis or coverage of the metric:
/// a failure of that request, never a figure.
BiBatchEntry biBatchEntryFromJson(
  BiBatchRequest request,
  Map<String, Object?>? raw,
) {
  if (raw == null) {
    return BiBatchEntry.failed(request.key, message: 'no answer');
  }
  if (!_sameMetric(kpiDefinitionOf(request.metricId), raw)) {
    return BiBatchEntry.failed(
      request.key,
      code: BiBatchEntry.incompatibleCode,
    );
  }
  final reader = JsonReader(raw, context: 'bi batch');
  final result = reader.objectOrNull('result');
  if (!reader.boolOr('ok', fallback: false) || result == null) {
    return BiBatchEntry.failed(
      request.key,
      code: reader.stringOrNull('code'),
      message: reader.stringOrNull('message'),
    );
  }
  if (request.figure case final figure?) {
    return BiBatchEntry.windowed(request.key, figure.parse(result.json));
  }
  if (request.sessions != null) {
    return BiBatchEntry.windowed(
      request.key,
      isSessionSalesKpi(request.metricId) ? sessionSalesAnswerFromJson(result.json) : sessionsHeldFromJson(result.json),
    );
  }
  return request.metricId == 'capacity.seat_utilisation'
      ? BiBatchEntry.seat(request.key, seatCapacityFromJson(result.json))
      : BiBatchEntry.finance(request.key, financeSummaryFromJson(result.json));
}

/// Reads a batch. The server answers it in one call; a fan-out stands in
/// where the single-figure repositories are all there is (tests, the demo).
abstract class KpiBatchReader {
  /// One entry per request, in order. Throws [KpiForbidden] when the reader
  /// may not see these figures here.
  Future<List<BiBatchEntry>> read(
    String workspaceId,
    List<BiBatchRequest> requests,
  );
}
