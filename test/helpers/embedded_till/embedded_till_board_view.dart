// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4452 (E01B) -- what a till board draws from a published layout, as the app's Dart reference computes it from its own
// layout model (TillLayout, #4448). The board's C (firmware/till/main/board_layout.c, #4589) computes the same view; both
// are held to contracts/embedded_till/v1/fixtures/layout_cases.json. The view's words are the fixture's.
import 'dart:convert';

import 'package:deskilo/features/money/domain/till_layout.dart';

/// The board's drawing ceilings (firmware/till/main/board_layout.h): pages, a grid's side, cells a page, label bytes.
abstract final class BoardLayoutBounds {
  static const int pages = 6;
  static const int gridSide = 12;
  static const int cellsPerPage = 24;
  static const int labelBytes = 23;
}

/// The sizes in the order the board takes them: its 480 x 320 is closest to a tablet's.
const _sizes = [TillLayoutSize.tablet, TillLayoutSize.phone, TillLayoutSize.desk];

bool _sells(TillWidgetKind k) => k == TillWidgetKind.itemKey || k == TillWidgetKind.categoryKey;

/// [text] cut to [BoardLayoutBounds.labelBytes] at a whole character.
String _cut(String text) {
  final out = StringBuffer();
  var bytes = 0;
  for (final r in text.runes) {
    final n = utf8.encode(String.fromCharCode(r)).length;
    if (bytes + n > BoardLayoutBounds.labelBytes) break;
    bytes += n;
    out.writeCharCode(r);
  }
  return out.toString();
}

/// The view the board draws of [layout] when it sells the products [productIds]; past the board's ceiling, no page and
/// `over` naming which ceiling.
Map<String, Object?> boardView(TillLayout layout, List<String> productIds) {
  // the board's width first; a size laid out with nothing to sell gives way to the first one that sells
  final order = [
    for (var k = 0; k < _sizes.length; k++)
      _sizes[(_sizes.indexWhere((s) => layout.pages.any((p) => p.grids[s]?.cells.any((c) => _sells(c.kind)) ?? false)).clamp(0, 2) + k) % 3],
  ];
  final pages = <Map<String, Object?>>[];
  final from = <int>[]; // the layout's index of each page drawn
  var labels = 0;
  for (var i = 0; i < layout.pages.length; i++) {
    final page = layout.pages[i];
    final grid = [for (final s in order) page.grids[s]].nonNulls.firstOrNull;
    if (grid == null || grid.cols < 1 || grid.rows < 1 || grid.cols > BoardLayoutBounds.gridSide || grid.rows > BoardLayoutBounds.gridSide) continue;
    // #4452 terminal_bounds: one page or one key past the ceiling refuses the layout whole
    if (pages.length >= BoardLayoutBounds.pages) return {'over': 'pages', 'pages': const <Object?>[], 'sells': false};
    if (grid.cells.length > BoardLayoutBounds.cellsPerPage) return {'over': 'keys', 'pages': const <Object?>[], 'sells': false};
    final cells = <Map<String, Object?>>[];
    for (final c in grid.cells) {
      if (cells.length >= BoardLayoutBounds.cellsPerPage) break;
      if (c.kindWire.isEmpty || c.col < 0 || c.row < 0 || c.colSpan < 1 || c.rowSpan < 1) continue;
      if (c.col + c.colSpan > grid.cols || c.row + c.rowSpan > grid.rows) continue;
      final kind = c.kind;
      final view = <String, Object?>{
        'kind': kind == TillWidgetKind.unknown ? 'other' : kind.wire,
        'col': c.col,
        'row': c.row,
        'col_span': c.colSpan,
        'row_span': c.rowSpan,
      };
      switch (kind) {
        case TillWidgetKind.itemKey:
          view['item'] = productIds.contains(c.itemId) ? c.itemId : null;
        case TillWidgetKind.categoryKey:
          view['page'] = c.targetPage;
          view['label'] = c.label.isNotEmpty && labels < BoardLayoutBounds.cellsPerPage ? _cut(c.label) : null;
          if (view['label'] != null) labels++;
        case TillWidgetKind.functionKey:
          final f = c.function!;
          view['function'] = f == TillFunction.unknown ? 'other' : f.wire;
        default:
      }
      cells.add(view);
    }
    from.add(i);
    pages.add({'name': page.name, 'cols': grid.cols, 'rows': grid.rows, 'cells': cells});
  }
  // a category key opens the page it names as the board drew it; one naming a page not drawn opens none
  for (final p in pages) {
    for (final c in (p['cells']! as List).cast<Map<String, Object?>>()) {
      if (c['kind'] == TillWidgetKind.categoryKey.wire && c['page'] != null) {
        final at = from.indexOf(c['page']! as int);
        c['page'] = at < 0 ? null : at;
      }
    }
  }
  final sells = pages.any(
    (p) =>
        (p['cells']! as List).cast<Map<String, Object?>>().any((c) => c['item'] != null || (c['kind'] == TillWidgetKind.categoryKey.wire && c['page'] != null)),
  );
  return {'pages': pages, 'sells': sells};
}
