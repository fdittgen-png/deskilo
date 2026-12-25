// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one figure of an export is asked: over which interval, narrowed to what, and why a figure is not asked at all. A
// figure that cannot be asked as the report shows it is left out with its reason; a wider one never takes its place.
//
// Pure Dart.
library;

import 'bi_batch.dart';
import 'bi_class_scope.dart';
import 'bi_modules.dart';
import 'bi_query.dart';
import 'bi_report_definition.dart';
import 'kpi_classes.dart';
import 'kpi_contract.dart';
import 'kpi_session_sales.dart';
import 'workspace_permission.dart';

/// Why a visual of the report is not in an export.
enum BiLeftOutReason {
  /// The figure is not one this export answers yet: the server said so
  /// (its per-figure `0A000`), or this client does not know the metric.
  notExportable,

  /// Its filters are not ones this export answers; the total is never
  /// printed in place of the narrower figure.
  unsupportedScope,

  /// It shows its figure in groups, and an export carries none.
  grouped,

  /// The period is a week, and the figure counts in whole months.
  notInWeeks,
}

/// `[from, to)` of a period on the workspace clock.
typedef BiWindow = ({DateTime from, DateTime to}) Function(BiPeriod period);

/// What a figure is narrowed to: one filter, or none for the whole business.
typedef _FigureScope = ({BiReportFilter? filter});

/// The figure of the places, narrowed to one level at most.
const _seatKpiId = 'capacity.seat_utilisation';

/// Whether [metricId] is one of the five figures of the classes held, which one answer holds together.
bool biIsHeldFigure(String metricId) => heldKpiIds.contains(metricId);

/// Whether [metricId] is of the classes, one of the five figures or of the three amounts: they take the same filters.
bool _ofClasses(String metricId) => biIsHeldFigure(metricId) || isSessionSalesKpi(metricId);

/// Why [visual] is not asked in [period], or the scope its figure is asked in: a [BiLeftOutReason] or a [_FigureScope].
Object biExportScopeOf(BiReportDefinition report, BiReportPage page, BiReportVisual visual, BiPeriod period) {
  final metricId = visual.metricId!;
  // Which figures an export answers is the server's to say (per figure);
  // a metric this client does not know cannot even be typed.
  if (kpiDefinitionOf(metricId) == null) return BiLeftOutReason.notExportable;
  if (!period.grain.wholeMonths && !_answers(metricId, period.grain)) return BiLeftOutReason.notInWeeks;
  if (visual.dimension != null) return BiLeftOutReason.grouped;
  final scope = report.scopeOf(page, visual);
  return (scope == null ? null : _oneFilter(metricId, scope)) ?? BiLeftOutReason.unsupportedScope;
}

/// Whether [report] narrows anything to a level, so that a copy of it has a level to name.
bool biNamesLevel(BiReportDefinition report) => [
  ...report.filters,
  for (final page in report.pages) ...[...page.filters, for (final v in page.visuals) ...v.filters],
].any((f) => f.dimension == BiDrill.levelParameter);

/// Whether the card of [metricId] answers periods as long as [grain].
bool _answers(String metricId, BiGrain grain) => biModules.any((m) => m.id == metricId && m.grains.contains(grain));

/// The scope [filters] narrow [metricId] to, or null when the figure cannot answer it: one filter for one value, of a
/// dimension the figure has. The same filter on the report and on the visual is one.
_FigureScope? _oneFilter(String metricId, List<BiReportFilter> filters) {
  if (filters.isEmpty) return (filter: null);
  if (_ofClasses(metricId)) {
    final held = biClassScopeOf(filters);
    return held.refused || held.unapplied.isNotEmpty ? null : (filter: held.filter);
  }
  final one = filters.first;
  final same = filters.every((f) => f.operator == 'eq' && f.dimension == one.dimension && f.value == one.value);
  return same && one.value.isNotEmpty && metricId == _seatKpiId && one.dimension == 'level' ? (filter: one) : null;
}

/// The request of [metricId] over [p]. The places and the classes are asked over the exact interval, narrowed to
/// [filter]; every other figure over whole months.
BiBatchRequest biExportRequest(String key, String metricId, BiPeriod p, BiReportFilter? filter, BiWindow window) {
  if (metricId == _seatKpiId) {
    final w = window(p);
    return BiBatchRequest.capacity(key: key, from: w.from, to: w.to, levelId: filter?.value);
  }
  if (biIsHeldFigure(metricId)) {
    final w = window(p);
    return BiBatchRequest.sessions(
      key: key,
      metricId: metricId,
      from: w.from,
      to: w.to,
      query: biClassQuery(biFigureFilterOf(filter)),
    );
  }
  if (isSessionSalesKpi(metricId)) {
    final w = window(p);
    return BiBatchRequest.sessionSales(
      key: key,
      metricId: metricId,
      from: w.from,
      to: w.to,
      query: biClassQuery(biFigureFilterOf(filter)),
    );
  }
  final months = biPeriodMonths(p);
  return BiBatchRequest.finance(key: key, metricId: metricId, fromMonth: months.from, toMonth: months.to);
}

/// The whole months of [p], `YYYY-MM` first and last.
({String from, String to}) biPeriodMonths(BiPeriod p) {
  String m(int month) => '${p.year}-${month.toString().padLeft(2, '0')}';
  return (from: m(p.startMonth), to: m(p.startMonth + p.grain.months - 1));
}

/// Whether a reader holding [mine] may export every figure of [asked], each with its scope: the right to export, the
/// rights of the figure's card, and the right to people for one teacher. The card of each figure asks for the very rights
/// the server's registry asks for, so nothing is refused here that the server gives; the server checks the same again.
bool biMayExport(Iterable<({String metricId, BiReportFilter? filter})> asked, Set<WorkspacePermission> mine) =>
    mine.contains(WorkspacePermission.exportData) &&
    asked.every(
      (a) =>
          biModules.any((m) => m.id == a.metricId && mine.containsAll(m.permissions)) &&
          (a.filter?.dimension != biTeacherDimension || mine.contains(WorkspacePermission.viewPersonalData)),
    );
