// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- what the layout editor does to a grid: add a widget at the first free place it fits, move a
// cell one step, make it one column or row larger or smaller, remove it. Every edit answers the new grid, or null when
// the step would leave the grid, shrink below the kind's span or lie on another cell -- the editor then disables that
// button, so a drag and its accessible twin cannot make a layout the server refuses.
import 'package:meta/meta.dart';

import 'till_layout.dart';

/// One step of a cell on its grid.
enum TillCellStep { left, right, up, down, wider, narrower, taller, shorter }

/// [g] with a [kind] cell of its smallest span at the first free place, reading row by row; null when none is free.
TillGrid? addCell(TillGrid g, TillWidgetKind kind, {Map<String, Object?> params = const {}}) {
  for (var row = 0; row + kind.minRows <= g.rows; row++) {
    for (var col = 0; col + kind.minCols <= g.cols; col++) {
      final cell = TillCell(kindWire: kind.wire, col: col, row: row, colSpan: kind.minCols, rowSpan: kind.minRows, params: params);
      if (_fits(g, cell, except: -1)) return g.withCells([...g.cells, cell]);
    }
  }
  return null;
}

/// [g] with cell [index] moved or resized by [step]; null when the result would not fit.
TillGrid? stepCell(TillGrid g, int index, TillCellStep step) {
  final c = g.cells[index];
  return switch (step) {
    TillCellStep.left => moveCellTo(g, index, c.col - 1, c.row),
    TillCellStep.right => moveCellTo(g, index, c.col + 1, c.row),
    TillCellStep.up => moveCellTo(g, index, c.col, c.row - 1),
    TillCellStep.down => moveCellTo(g, index, c.col, c.row + 1),
    TillCellStep.wider => resizeCellTo(g, index, c.colSpan + 1, c.rowSpan),
    TillCellStep.narrower => resizeCellTo(g, index, c.colSpan - 1, c.rowSpan),
    TillCellStep.taller => resizeCellTo(g, index, c.colSpan, c.rowSpan + 1),
    TillCellStep.shorter => resizeCellTo(g, index, c.colSpan, c.rowSpan - 1),
  };
}

/// [g] with cell [index] placed at [col], [row] (a drag's drop); null when it would leave the grid or lie on another cell.
TillGrid? moveCellTo(TillGrid g, int index, int col, int row) => _replaced(g, index, g.cells[index].moved(col: col, row: row));

/// [g] with cell [index] given [colSpan] by [rowSpan] (a resize handle); null when it would shrink below the kind's
/// smallest span, leave the grid or lie on another cell.
TillGrid? resizeCellTo(TillGrid g, int index, int colSpan, int rowSpan) {
  final c = g.cells[index];
  if (colSpan < c.kind.minCols || rowSpan < c.kind.minRows) return null;
  return _replaced(g, index, c.moved(colSpan: colSpan, rowSpan: rowSpan));
}

TillGrid? _replaced(TillGrid g, int index, TillCell next) =>
    _fits(g, next, except: index) ? g.withCells([...g.cells.take(index), next, ...g.cells.skip(index + 1)]) : null;

/// [g] without cell [index].
TillGrid removeCell(TillGrid g, int index) => g.withCells([for (var i = 0; i < g.cells.length; i++) if (i != index) g.cells[i]]);

bool _fits(TillGrid g, TillCell c, {required int except}) {
  if (c.col < 0 || c.row < 0 || c.col + c.colSpan > g.cols || c.row + c.rowSpan > g.rows) return false;
  for (var i = 0; i < g.cells.length; i++) {
    if (i != except && g.cells[i].overlaps(c)) return false;
  }
  return true;
}

/// #4600 -- [g] laid out the other way: its columns become rows, and its cells, in the order a turned reading meets them
/// (column by column), each take the first free place at their own span (narrowed to the grid), else at their kind's
/// smallest. A cell with no room left is not carried. What it answers is always a grid the server takes.
@visibleForTesting
TillGrid turnTillGrid(TillGrid g) {
  var out = TillGrid(cols: g.rows, rows: g.cols);
  final order = [...g.cells]..sort((a, b) => a.col != b.col ? a.col.compareTo(b.col) : a.row.compareTo(b.row));
  for (final c in order) {
    final k = c.kind;
    final spans = {
      (c.colSpan.clamp(k.minCols, out.cols), c.rowSpan.clamp(k.minRows, out.rows)),
      (k.minCols, k.minRows),
    };
    out = _placed(out, c, spans) ?? out;
  }
  return out;
}

/// [g] with [c] at the first free place, reading row by row, at the first of [spans] that fits; null when none does.
TillGrid? _placed(TillGrid g, TillCell c, Set<(int, int)> spans) {
  for (final (cs, rs) in spans) {
    for (var row = 0; row + rs <= g.rows; row++) {
      for (var col = 0; col + cs <= g.cols; col++) {
        final at = TillCell(kindWire: c.kindWire, col: col, row: row, colSpan: cs, rowSpan: rs, params: c.params);
        if (_fits(g, at, except: -1)) return g.withCells([...g.cells, at]);
      }
    }
  }
  return null;
}

/// #4600 -- the grid the editor shows of [page] at [size]: its own, or for a turned size it has none of yet, its usual
/// grid turned (stored only once it is edited); null for a size the page has no grid of.
TillGrid? tillEditGrid(TillPage page, TillLayoutSize size) {
  final own = page.grids[size];
  if (own != null || size == size.base) return own;
  final usual = page.grids[size.base];
  return usual == null ? null : turnTillGrid(usual);
}
