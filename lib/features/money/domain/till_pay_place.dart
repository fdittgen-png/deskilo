// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the total and the pay keys of a till stand: among the keys of its layout while the whole layout is in sight, else
// in a bar under the basket that nothing scrolls away. One rule for every size, so a cashier never looks for the payment
// and never sees it twice.
import 'dart:math' as math;

import 'till_layout.dart';

/// Below this many pixels on its shorter side a window is a phone's, held tall or wide.
const double _phoneSide = 600;

/// The height kept free for the keyboard of a phone. How high it is is only known once it is open, and the payment does
/// not move when it opens, so a layout counts as whole in sight only where it is so above a keyboard too.
const double tillKeyboardRoom = 300;

/// The lowest basket cell that has room for a line beside the total and the pay keys of the basket itself.
const double _basketWithPayment = 320;

/// Whether a window of [width] x [height] is a phone's.
bool tillOnPhone({required double width, required double height}) => math.min(width, height) < _phoneSide;

/// Whether [cell] shows the total or takes the payment: what moves to the bar.
bool _pays(TillCell cell) =>
    cell.kind == TillWidgetKind.totalDisplay || cell.function == TillFunction.payCash || cell.function == TillFunction.payCard;

/// Whether the total and the pay keys stand in the bar and not among the keys of [layout], on a window of
/// [width] x [height] whose keys have [room] pixels of height.
///
/// A layout keeps them where all its pages are whole in [room] without scrolling: [rowHeight] for each row and what
/// [above] says stands over the grid of a page. A layout that places none of them has them in the basket's own bar, and
/// one whose basket cell is too low for that bar gets it under the grid.
bool tillPaysInBar(
  TillLayout layout, {
  required double width,
  required double height,
  required double room,
  required double rowHeight,
  required double Function(int page) above,
}) {
  final grids = [for (final p in layout.pages) tillWindowGrid(p.grids, width: width, height: height)];
  final shown = tillShownOnEveryPage(layout, width: width, height: height);
  final placed = grids.any((g) => g.cells.any(_pays));
  if (!placed && !shown.contains(TillWidgetKind.basket)) return true;
  for (final (page, grid) in grids.indexed) {
    if (above(page) + grid.rows * rowHeight > room) return true;
  }
  final all = shown.containsAll(const {TillWidgetKind.totalDisplay, TillFunction.payCash, TillFunction.payCard});
  return !all && grids.any((g) => g.cells.any((c) => c.kind == TillWidgetKind.basket && c.rowSpan * rowHeight < _basketWithPayment));
}

/// What a till shows of a layout: the functions and tools of every page ([shown]), and whether the total and the pay keys
/// stand in the bar ([paysInBar]) and not among them. On an [emptyPage] nothing can be rung up: the till explains it there.
class TillInSight {
  const TillInSight({this.shown = const {}, this.paysInBar = true, this.emptyPage = false});

  /// What [layout] really has in sight on a window of [width] x [height]: with the payment in the bar the layout shows
  /// neither the total nor a pay key, and its Next customer may be scrolled away.
  factory TillInSight.of(TillLayout layout, {required double width, required double height, required bool paysInBar, bool emptyPage = false}) {
    final shown = tillShownOnEveryPage(layout, width: width, height: height);
    return TillInSight(
      paysInBar: paysInBar,
      emptyPage: emptyPage,
      shown: paysInBar
          ? shown.difference(const {TillWidgetKind.totalDisplay, TillFunction.payCash, TillFunction.payCard, TillFunction.nextCustomer})
          : shown,
    );
  }

  final Set<Enum> shown;
  final bool paysInBar;
  final bool emptyPage;

  /// Whether the layout shows [part] on every page.
  bool has(Enum part) => shown.contains(part);

  @override
  bool operator ==(Object other) =>
      other is TillInSight && other.paysInBar == paysInBar && other.emptyPage == emptyPage && other.shown.length == shown.length && other.shown.containsAll(shown);

  @override
  int get hashCode => Object.hash(paysInBar, emptyPage, Object.hashAllUnordered(shown));
}

/// A cell to draw, with its place [index] in the layout, which names its key whatever is left out before it.
typedef TillPlacedCell = ({int index, TillCell cell});

/// The rows and cells of [grid] as the till draws them; with [paysInBar] without the total and the pay keys, and the rows
/// that only they filled are closed.
({int rows, List<TillPlacedCell> cells}) tillDrawnGrid(TillGrid grid, {required bool paysInBar}) {
  final all = [for (final (i, c) in grid.cells.indexed) (index: i, cell: c)];
  if (!paysInBar || !grid.cells.any(_pays)) return (rows: grid.rows, cells: all);
  final kept = [for (final c in all) if (!_pays(c.cell)) c];
  bool covers(TillCell c, int row) => c.row <= row && row < c.row + c.rowSpan;
  final closed = [
    for (var row = 0; row < grid.rows; row++)
      if (!kept.any((c) => covers(c.cell, row)) && grid.cells.any((c) => _pays(c) && covers(c, row))) row,
  ];
  return (
    rows: grid.rows - closed.length,
    cells: [for (final c in kept) (index: c.index, cell: c.cell.moved(row: c.cell.row - closed.where((r) => r < c.cell.row).length))],
  );
}
