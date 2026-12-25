// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One frozen answer behind every printed and exported copy of a report. The
// report is planned into figure requests ([biSnapshotPlan]); the server
// answers them once, under the reader's current rights and their right to
// export (`bi_export_snapshot_v1`); [biReportSnapshotOf] types that answer.
// The preview, the PDF, the CSV and the workbook all read THIS value, so the
// four cannot disagree and none of them asks the server a second time.
//
// A figure that could not be given is a failure of that figure, never a
// zero; a visual this export cannot answer is listed as left out, never
// approximated; each amount keeps its own currency.
//
// Pure Dart.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/codes/pg_code.dart';
import 'bi_batch.dart';
import 'bi_export_question.dart';
import 'bi_query.dart';
import 'bi_report_definition.dart';
import 'bi_report_edit.dart';
import 'bi_result.dart';
import 'kpi_contract.dart';
import 'kpi_sessions.dart';
import 'session_measure.dart';

export 'bi_export_question.dart' show BiLeftOutReason, BiWindow, biPeriodMonths;

/// The files a snapshot may become.
enum BiExportFormat {
  pdf,
  csv,
  xlsx,
}

/// How one export failed, as the person can act on it.
enum BiExportFailure {
  /// The reader may not export these figures (exportData, a figure's
  /// rights, another workspace, a report they cannot read).
  forbidden,

  /// Exporting is switched off in this workspace, or the format is.
  off,

  /// More figures than one export may carry: narrow the report.
  tooLarge,

  /// The report changed since it was opened.
  stale,

  /// Nothing in the report can be exported.
  empty,

  /// The period is a week, and every figure left out for it counts in whole months: nothing else is left to export.
  week,

  /// The request was malformed or the answer did not hold together.
  invalid,

  /// The server could not be reached or did not answer.
  unavailable,
}

class BiExportRefused implements Exception {
  const BiExportRefused(this.failure);
  final BiExportFailure failure;

  @override
  String toString() => 'BiExportRefused(${failure.name})';
}

/// The code of a figure the server does not answer in an export: a metric
/// the batch does not answer, or one at another version there.
const _notAnswered = PgCode.featureNotSupported;

/// A visual of the report with the periods it shows.
class BiSnapshotItem {
  const BiSnapshotItem({
    required this.pageIndex,
    required this.page,
    required this.visual,
    required this.periods,
    required this.keys,
    this.filter,
  });

  final int pageIndex;
  final BiReportPage page;
  final BiReportVisual visual;

  /// Oldest first; one for a figure card, the evolution for a chart or a
  /// table.
  final List<BiPeriod> periods;

  /// The request key of each period, in [periods] order.
  final List<String> keys;

  /// The one filter the figure is narrowed to; null for the whole business.
  final BiReportFilter? filter;
}

class BiLeftOut {
  const BiLeftOut(this.page, this.visual, this.reason);
  final BiReportPage page;
  final BiReportVisual visual;
  final BiLeftOutReason reason;
}

/// What an export of a report asks.
class BiSnapshotPlan {
  const BiSnapshotPlan({
    required this.report,
    required this.period,
    required this.items,
    required this.leftOut,
    required this.requests,
  });

  final BiReportDefinition report;
  final BiPeriod period;
  final List<BiSnapshotItem> items;

  /// Before the answer: what the plan cannot ask. In a snapshot's plan,
  /// also the figures the server did not answer, in the report's order.
  final List<BiLeftOut> leftOut;

  /// Every distinct figure, once.
  final List<BiBatchRequest> requests;
}

/// The requests of [report] for [period]: a figure card asks the period, a
/// chart or a table its last [seriesLength] periods. A figure asked by two
/// visuals is asked once. Refuses ([BiExportFailure.tooLarge]) a report
/// asking more than [limit] figures, and ([BiExportFailure.empty]) one with
/// nothing to export. A figure that counts in whole months is left out of a
/// week by name; when that leaves nothing, the week is refused
/// ([BiExportFailure.week]).
///
/// The five figures of the classes are asked once per period and scope,
/// under the name of the first the report holds: the server lets the export
/// of a saved report name that report's figures only.
BiSnapshotPlan biSnapshotPlan(
  BiReportDefinition report, {
  required BiPeriod period,
  required int seriesLength,
  required BiWindow window,
  required int limit,
}) {
  final items = <BiSnapshotItem>[];
  final leftOut = <BiLeftOut>[];
  final asked = _Asked(window);

  for (final (pageIndex, page) in report.pages.indexed) {
    for (final visual in biVisualsInOrder(page.visuals)) {
      final metricId = visual.metricId;
      // A text is printed as it is: nothing to ask.
      if (visual.type == BiVisualType.text || metricId == null) continue;
      switch (biExportScopeOf(report, page, visual, period)) {
        case final BiLeftOutReason reason:
          leftOut.add(BiLeftOut(page, visual, reason));
        case (filter: final BiReportFilter? filter):
          final periods = _periodsOf(visual, period, seriesLength);
          items.add(
            BiSnapshotItem(
              pageIndex: pageIndex,
              page: page,
              visual: visual,
              periods: periods,
              keys: [for (final p in periods) asked.ask(metricId, p, filter)],
              filter: filter,
            ),
          );
      }
    }
  }
  if (items.isEmpty) throw BiExportRefused(_nothingLeft(leftOut));
  if (asked.requests.length > limit) {
    throw const BiExportRefused(BiExportFailure.tooLarge);
  }
  return BiSnapshotPlan(
    report: report,
    period: period,
    items: items,
    leftOut: leftOut,
    requests: asked.requests,
  );
}

/// The periods [visual] shows, oldest first: a figure card its own, a chart or a table the last [length].
List<BiPeriod> _periodsOf(BiReportVisual visual, BiPeriod period, int length) => [
  for (var i = visual.type == BiVisualType.kpi ? 0 : length - 1; i >= 0; i--) period.shift(-i),
];

/// Why an export that leaves everything out is refused: for its week when a figure was left out for it.
BiExportFailure _nothingLeft(List<BiLeftOut> leftOut) =>
    leftOut.any((l) => l.reason == BiLeftOutReason.notInWeeks) ? BiExportFailure.week : BiExportFailure.empty;

/// The requests of one export while it is planned, each distinct one once.
class _Asked {
  _Asked(this._window);

  final BiWindow _window;
  final requests = <BiBatchRequest>[];
  final _keyOf = <String, String>{};

  /// The figure of the classes their one answer is asked under.
  String? _held;

  /// The key of the request for [metricId] over [p] under [filter], new or already asked.
  String ask(String metricId, BiPeriod p, BiReportFilter? filter) {
    final name = biIsHeldFigure(metricId) ? _held ??= metricId : metricId;
    final r = biExportRequest('r${requests.length}', name, p, filter, _window);
    final known = _keyOf[r.identity];
    if (known != null) return known;
    requests.add(r);
    return _keyOf[r.identity] = r.key;
  }
}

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
  bool get none => withheld || (failure == null && value == null && measure.detail is SessionMeasure);

  num? get value => failure != null ? null : measure.value(metric.aggregation);

  /// Measured but qualified: part of the period not covered, or stale.
  bool get qualified =>
      measure.quality.contains(KpiQuality.partial) ||
      measure.quality.contains(KpiQuality.stale);
}

/// A visual with its figures, in its report's order.
class BiSnapshotVisual {
  const BiSnapshotVisual({required this.item, required this.figures, this.scopeName});
  final BiSnapshotItem item;

  /// The name the business gave what the figures are narrowed to (a teacher,
  /// a service, a room), as the answer tells it; null when it tells none.
  final String? scopeName;

  /// One per period of [item], oldest first.
  final List<BiSnapshotFigure> figures;
}

/// Who and what the snapshot is of: everything the printout names.
class BiSnapshotSource {
  const BiSnapshotSource({
    required this.workspaceId,
    required this.workspaceName,
    required this.reportName,
    this.reportId,
    this.reportRevision,
    this.groupedBy,
  });

  final String workspaceId;
  final String workspaceName;
  final String reportName;

  /// The saved report's id and revision; null for an unsaved analysis.
  final String? reportId;
  final int? reportRevision;

  /// The dimension the page on screen is grouped by. An export carries no
  /// groups, so every copy says that this one is not in it.
  final String? groupedBy;
}

/// The frozen answer every copy of one export is made from.
class BiReportSnapshot {
  const BiReportSnapshot({
    required this.source,
    required this.plan,
    required this.format,
    required this.computedAt,
    required this.hash,
    required this.visuals,
  });

  final BiSnapshotSource source;
  final BiSnapshotPlan plan;
  final BiExportFormat format;

  /// When the server computed the figures (one statement, one snapshot).
  final DateTime computedAt;

  /// The server's digest of the figures it gave.
  final String hash;

  /// The digest as the person reads it, in the preview, the printout and
  /// the file name: its first 12 characters.
  String get digest => hash.length > 12 ? hash.substring(0, 12) : hash;
  final List<BiSnapshotVisual> visuals;

  BiReportDefinition get report => plan.report;
  BiPeriod get period => plan.period;

  Iterable<BiSnapshotFigure> get figures => visuals.expand((v) => v.figures);

  /// Not every figure is known and whole: a failure, an unknown or a
  /// qualified figure, or a visual left out. A partial export never
  /// claims to be complete, whatever the print layout says.
  bool get partial =>
      plan.leftOut.isNotEmpty ||
      figures.any((f) => f.value == null || f.qualified);

  /// Holds an amount: a management figure, not statutory accounts.
  bool get financial =>
      figures.any((f) => f.metric.disclosure == KpiDisclosure.financial);

  /// The currencies of the amounts, each kept apart.
  Set<String> get currencies => {
    for (final f in figures)
      if (f.currency.isNotEmpty) f.currency,
  };

  /// The metrics the snapshot holds, once each, in reading order.
  List<KpiDefinition> get metrics =>
      {for (final f in figures) f.metric.id: f.metric}.values.toList();
}

/// The answer of `bi_export_snapshot_v1` for [plan], typed. An answer about
/// another workspace, or without a time or digest, is refused, never shown;
/// an answer the plan did not ask is ignored, a request it does not answer
/// is that figure's failure. A visual none of whose figures the server
/// answers in an export (`0A000`) is left out as [BiLeftOutReason.notExportable],
/// so the server's list of exportable figures is the only one.
BiReportSnapshot biReportSnapshotOf(
  BiSnapshotPlan plan,
  Object? answer, {
  required BiSnapshotSource source,
  required BiExportFormat format,
}) {
  final reader = JsonReader.of(answer, context: 'bi export');
  final computedAt = DateTime.tryParse(reader.stringOr('computed_at'));
  final hash = reader.stringOr('hash');
  if (reader.stringOr('workspace_id') != source.workspaceId ||
      computedAt == null ||
      hash.isEmpty ||
      reader.stringOr('format') != format.name) {
    throw const BiExportRefused(BiExportFailure.invalid);
  }
  final byKey = <String, Map<String, Object?>>{
    for (final raw in reader.list('results'))
      JsonReader.of(raw).stringOr('request_key'): JsonReader.of(raw).json,
  };
  // One answer holds five figures of the classes: it is read once.
  final entries = {
    for (final r in plan.requests) r.key: biBatchEntryFromJson(r, byKey[r.key]),
  };
  final visuals = <BiSnapshotVisual>[];
  final leftOut = [...plan.leftOut];
  for (final item in plan.items) {
    final figures = [
      for (final (i, p) in item.periods.indexed)
        _figure(entries[item.keys[i]]!, item.visual.metricId!, p),
    ];
    if (figures.every((f) => f.failure == _notAnswered)) {
      leftOut.add(
        BiLeftOut(item.page, item.visual, BiLeftOutReason.notExportable),
      );
    } else {
      visuals.add(
        BiSnapshotVisual(
          item: item,
          figures: figures,
          scopeName: _scopeName(item, entries),
        ),
      );
    }
  }
  // Nothing the server answers in an export: nothing to export.
  if (visuals.isEmpty) throw const BiExportRefused(BiExportFailure.empty);
  final order = Map<BiReportVisual, int>.identity();
  for (final page in plan.report.pages) {
    for (final visual in biVisualsInOrder(page.visuals)) {
      order[visual] = order.length;
    }
  }
  leftOut.sort((a, b) => order[a.visual]!.compareTo(order[b.visual]!));
  return BiReportSnapshot(
    source: source,
    plan: BiSnapshotPlan(
      report: plan.report,
      period: plan.period,
      items: [for (final v in visuals) v.item],
      leftOut: leftOut,
      requests: plan.requests,
    ),
    format: format,
    computedAt: computedAt,
    hash: hash,
    visuals: visuals,
  );
}

/// The name of what [item] is narrowed to: that of the part its answers were
/// cut into, the newest first.
String? _scopeName(BiSnapshotItem item, Map<String, BiBatchEntry> entries) {
  for (final key in item.keys.reversed) {
    if (entries[key]!.figure case SessionsHeldKpi(:final parts)) {
      for (final part in parts) {
        if (part.key == item.filter?.value && part.name.isNotEmpty) return part.name;
      }
    }
  }
  return null;
}

/// The figure [metricId] over [p] in the answer [e].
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

/// The export read (`bi_export_snapshot_v1`): the server checks the right
/// to export and every figure's own rights, then answers the figures of one
/// snapshot. Throws [BiExportRefused].
abstract interface class BiExportRepository {
  Future<Object?> snapshot(
    String workspaceId, {
    required List<BiBatchRequest> requests,
    required BiExportFormat format,
    String? reportId,
    int? reportRevision,
  });
}
