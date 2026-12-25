// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one figure of an export is asked: over which interval, narrowed to what, and why a figure is not asked at all. A
// figure that cannot be asked as the report shows it is left out with its reason; a wider one never takes its place.
//
// Pure Dart.
library;

import 'bi_batch.dart';
import 'bi_modules.dart';
import 'bi_query.dart';
import 'bi_report_definition.dart';
import 'kpi_classes.dart';
import 'kpi_contract.dart';
import 'kpi_sessions.dart';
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

/// Whether the card of [metricId] answers periods as long as [grain].
bool _answers(String metricId, BiGrain grain) => biModules.any((m) => m.id == metricId && m.grains.contains(grain));

/// The scope [filters] narrow [metricId] to, or null when the figure cannot answer it: one filter for one value, of a
/// dimension the figure has. The same filter on the report and on the visual is one.
_FigureScope? _oneFilter(String metricId, List<BiReportFilter> filters) {
  if (filters.isEmpty) return (filter: null);
  final one = filters.first;
  final dimensions = metricId == _seatKpiId
      ? const {'level'}
      : biIsHeldFigure(metricId)
      ? SessionKpiDimension.values.asNameMap().keys
      : const <String>{};
  final same = filters.every((f) => f.operator == 'eq' && f.dimension == one.dimension && f.value == one.value);
  return same && one.value.isNotEmpty && dimensions.contains(one.dimension) ? (filter: one) : null;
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
      query: _heldQuery(filter),
    );
  }
  final months = biPeriodMonths(p);
  return BiBatchRequest.finance(key: key, metricId: metricId, fromMonth: months.from, toMonth: months.to);
}

/// The question on the classes [filter] admits. It is also cut by what has a name of its own (a service, a room, a
/// teacher), because only a part of the answer carries that name: figure and name then come from one moment.
SessionKpiQuery _heldQuery(BiReportFilter? filter) {
  if (filter == null) return const SessionKpiQuery();
  final by = SessionKpiDimension.values.asNameMap()[filter.dimension]!;
  final numbered = by == SessionKpiDimension.weekday || by == SessionKpiDimension.hour;
  return SessionKpiQuery(cut: numbered ? null : by, filterBy: by, filterValue: filter.value);
}

/// The whole months of [p], `YYYY-MM` first and last.
({String from, String to}) biPeriodMonths(BiPeriod p) {
  String m(int month) => '${p.year}-${month.toString().padLeft(2, '0')}';
  return (from: m(p.startMonth), to: m(p.startMonth + p.grain.months - 1));
}

/// Whether a reader holding [mine] may export the figures of the classes among [asked], each with its scope: the right
/// to export, the rights of the card, and the right to people for one teacher. The server checks the same again; every
/// other figure is the server's alone to refuse.
bool biMayExport(Iterable<({String metricId, BiReportFilter? filter})> asked, Set<WorkspacePermission> mine) =>
    mine.contains(WorkspacePermission.exportData) &&
    asked.where((a) => biIsHeldFigure(a.metricId)).every(
      (a) =>
          biModules.any((m) => m.id == a.metricId && mine.containsAll(m.permissions)) &&
          (a.filter?.dimension != biTeacherDimension || mine.contains(WorkspacePermission.viewPersonalData)),
    );
