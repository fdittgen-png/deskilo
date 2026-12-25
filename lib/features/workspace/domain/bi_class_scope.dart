// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the filters of a report do to the figures of the classes held: one filter for one value (a service, a room, a day
// of the week, an hour or a teacher) is asked of the server, on the page exactly as in an export. Several of them have no
// one answer, and the figure then says so: the whole business never stands in for the part that was asked.
//
// Pure Dart.
library;

import 'bi_modules.dart';
import 'bi_query.dart';
import 'bi_report_definition.dart';
import 'kpi_sessions.dart';

/// How a page names the teacher [id] the server calls [name].
typedef BiTeacherName = String Function(String id, String name);

/// Whether a filter by [dimension] is one of the classes held.
bool biIsClassDimension(String dimension) => SessionKpiDimension.values.asNameMap().containsKey(dimension);

/// Whether [next] takes the place of [old] at the same level of a report: the same dimension, or both of the classes, of
/// which one filter stands at a time.
bool biReplacesFilter(BiReportFilter next, BiReportFilter old) =>
    old.dimension == next.dimension || (biIsClassDimension(old.dimension) && biIsClassDimension(next.dimension));

/// What the filters reaching a figure of the classes come to.
class BiClassScope {
  const BiClassScope._({this.filter, this.unapplied = const [], this.refused = false});

  /// The one filter the figure is asked with; null for the whole business.
  final BiReportFilter? filter;

  /// The filters of another figure's dimension, a level: the figure says that they do not reach it.
  final List<BiReportFilter> unapplied;

  /// Whether the filters of the classes have no one answer, so that the figure shows no number.
  final bool refused;
}

/// The scope [filters] put on a figure of the classes. The same filter on the report and on the visual is one.
BiClassScope biClassScopeOf(List<BiReportFilter> filters) {
  final own = filters.where((f) => biIsClassDimension(f.dimension)).toList();
  final other = filters.where((f) => !biIsClassDimension(f.dimension)).toList();
  if (own.isEmpty) return BiClassScope._(unapplied: other);
  final one = own.first;
  final same = own.every((f) => f.operator == 'eq' && f.dimension == one.dimension && f.value == one.value);
  return same && one.value.isNotEmpty
      ? BiClassScope._(filter: one, unapplied: other)
      : BiClassScope._(unapplied: other, refused: true);
}

/// [filter] as the question of a page carries it.
BiFigureFilter? biFigureFilterOf(BiReportFilter? filter) =>
    filter == null ? null : (by: filter.dimension, value: filter.value);

/// The question on the classes [filter] admits, cut by [cut]. Without a cut it is cut by what has a name of its own (a
/// service, a room, a teacher), because only a part of the answer carries that name: figure and name then come from one
/// moment, on the page and in an export.
SessionKpiQuery biClassQuery(BiFigureFilter? filter, {SessionKpiDimension? cut}) {
  if (filter == null) return SessionKpiQuery(cut: cut);
  final by = SessionKpiDimension.values.asNameMap()[filter.by]!;
  final numbered = by == SessionKpiDimension.weekday || by == SessionKpiDimension.hour;
  return SessionKpiQuery(cut: cut ?? (numbered ? null : by), filterBy: by, filterValue: filter.value);
}

/// One card of the analysis page: its figure, the filter it is asked with, and what it has to say about the filters of
/// the open report that do not reach it.
typedef BiPageCard = ({BiModule module, BiFigureFilter? filter, bool unapplied, bool refused});

/// The page of [report] that shows [cards]: the first with these very cards, else the first holding all of them (a reader
/// may see fewer than the report names), else the first.
int biPageShowing(BiReportDefinition report, List<String> cards) {
  bool exactly(List<String> own) => own.length == cards.length && own.indexed.every((e) => cards[e.$1] == e.$2);
  final pages = [for (final p in report.pages) BiReportDefinition.cardsOf(p)];
  final exact = pages.indexWhere(exactly);
  if (exact >= 0) return exact;
  final holding = cards.isEmpty ? -1 : pages.indexWhere((own) => own.toSet().containsAll(cards));
  return holding < 0 ? 0 : holding;
}

/// The cards for [shown], each under the filters of the open [report] that reach it: the report's, its page's and its own
/// visual's. A card the page does not hold stands under the report's and the page's.
List<BiPageCard> biPageCards(List<BiModule> shown, BiReportDefinition? report) {
  if (report == null) {
    return [for (final m in shown) (module: m, filter: null, unapplied: false, refused: false)];
  }
  final page = report.pages[biPageShowing(report, [for (final m in shown) m.id])];
  final left = page.visuals.toList()..sort((a, b) => a.layout.order.compareTo(b.layout.order));
  BiPageCard card(BiModule m) {
    final at = left.indexWhere((v) => v.metricId == m.id);
    final visual = at < 0 ? null : left.removeAt(at);
    final scope = visual == null ? [...report.filters, ...page.filters] : report.scopeOf(page, visual);
    if (scope == null) return (module: m, filter: null, unapplied: false, refused: true);
    if (!m.groupings.any(biIsClassDimension)) {
      return (module: m, filter: null, unapplied: scope.isNotEmpty, refused: false);
    }
    final held = biClassScopeOf(scope);
    return (
      module: m,
      filter: biFigureFilterOf(held.filter),
      unapplied: held.unapplied.isNotEmpty,
      refused: held.refused,
    );
  }

  return [for (final m in shown) card(m)];
}
