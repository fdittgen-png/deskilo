// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4455 terminal_layout_preview -- what a till board draws of a published layout, as the app shows it before a board
// is connected and on the board's card: its pages, each key at its place, and for each key whether the board runs it.
// The same reading as the board's (firmware/till/main/board_layout.c), held to contracts/embedded_till/v1/fixtures/
// layout_cases.json by the contract test.
import 'dart:convert';

import 'till_board_bounds.dart';
import 'till_layout.dart';

/// What a key does on a board.
enum TillBoardKey {
  /// The board runs it.
  runs,

  /// An item key whose item is no longer sold: drawn greyed out.
  itemGone,

  /// A category key that opens no page the board draws: drawn greyed out.
  noPage,

  /// A key the board does not run yet (card, discount, calculator...): drawn greyed out with its name.
  appOnly,
}

/// The kinds a board runs, and the functions it runs of a function key.
const _boardKinds = {
  TillWidgetKind.itemKey,
  TillWidgetKind.categoryKey,
  TillWidgetKind.functionKey,
  TillWidgetKind.keypad,
  TillWidgetKind.basket,
  TillWidgetKind.totalDisplay,
};
const _boardFunctions = {
  TillFunction.payCash,
  TillFunction.nextCustomer,
  TillFunction.quantityTimes,
};

/// The bytes of a category key's label a board draws (BL_LABEL less its end).
const _labelBytes = 23;

/// One key as a board draws it.
class TillBoardCell {
  const TillBoardCell({
    required this.cell,
    required this.state,
    this.itemId,
    this.page,
    this.label,
  });

  /// The key as the layout holds it.
  final TillCell cell;
  final TillBoardKey state;

  /// An item key's item while it is sold, else null.
  final String? itemId;

  /// A category key's page as the board draws it (a page left out before it moves the others up), else null.
  final int? page;

  /// A category key's label cut to what the board draws, or null.
  final String? label;
}

class TillBoardPage {
  const TillBoardPage({
    required this.name,
    required this.cols,
    required this.rows,
    required this.cells,
  });

  final String name;
  final int cols;
  final int rows;
  final List<TillBoardCell> cells;
}

/// What a board draws of a layout: no page and [over] set when the layout is past its ceiling.
class TillBoardView {
  const TillBoardView({required this.pages, this.over});

  final List<TillBoardPage> pages;
  final TillBoardOver? over;

  /// Whether a key sells on it: an item still sold, or a category key that opens a page. Otherwise the board keeps the
  /// keys it makes from the items.
  bool get sells =>
      pages.any((p) => p.cells.any((c) => c.itemId != null || c.page != null));

  /// The keys the board draws but does not run.
  Iterable<TillBoardCell> get greyed =>
      pages.expand((p) => p.cells).where((c) => c.state != TillBoardKey.runs);
}

/// [text] cut to [_labelBytes] at a whole character.
String _cut(String text) {
  final out = StringBuffer();
  var bytes = 0;
  for (final r in text.runes) {
    final n = utf8.encode(String.fromCharCode(r)).length;
    if (bytes + n > _labelBytes) break;
    bytes += n;
    out.writeCharCode(r);
  }
  return out.toString();
}

/// The category keys' labels a board keeps: as many as it has keys on a page, in the order it reads them.
class _Labels {
  var _n = 0;

  String? take(String label) {
    if (label.isEmpty || _n >= TillBoardBounds.maxKeys) return null;
    _n++;
    return _cut(label);
  }
}

bool _fits(TillCell c, TillGrid grid) =>
    c.kindWire.isNotEmpty &&
    c.col >= 0 &&
    c.row >= 0 &&
    c.colSpan >= 1 &&
    c.rowSpan >= 1 &&
    c.col + c.colSpan <= grid.cols &&
    c.row + c.rowSpan <= grid.rows;

/// The pages a board draws of [layout]: each with its layout index, the grid it takes and the cells that fit it.
List<({int index, TillPage page, TillGrid grid})> _drawn(TillLayout layout) {
  final order = tillBoardSizeOrder(layout);
  return [
    for (final (i, page) in layout.pages.indexed)
      if (tillBoardGrid(page, order) case final grid?)
        (index: i, page: page, grid: grid),
  ];
}

/// One key as a board draws it; [from] is the layout index of each page drawn.
TillBoardCell _cellOf(
  TillCell c,
  Set<String> sold,
  List<int> from,
  _Labels labels,
) {
  switch (c.kind) {
    case TillWidgetKind.itemKey:
      final id = sold.contains(c.itemId) ? c.itemId : null;
      return TillBoardCell(
        cell: c,
        state: id == null ? TillBoardKey.itemGone : TillBoardKey.runs,
        itemId: id,
      );
    case TillWidgetKind.categoryKey:
      final at = c.targetPage == null ? -1 : from.indexOf(c.targetPage!);
      return TillBoardCell(
        cell: c,
        state: at < 0 ? TillBoardKey.noPage : TillBoardKey.runs,
        page: at < 0 ? null : at,
        label: labels.take(c.label),
      );
    case TillWidgetKind.functionKey:
      return TillBoardCell(
        cell: c,
        state: _boardFunctions.contains(c.function)
            ? TillBoardKey.runs
            : TillBoardKey.appOnly,
      );
    default:
      return TillBoardCell(
        cell: c,
        state: _boardKinds.contains(c.kind)
            ? TillBoardKey.runs
            : TillBoardKey.appOnly,
      );
  }
}

/// What a board draws of [layout] when it sells the items [sold].
TillBoardView tillBoardViewOf(TillLayout layout, Set<String> sold) {
  final over = tillBoardOver(layout);
  if (over != null) return TillBoardView(pages: const [], over: over);
  final drawn = _drawn(layout);
  final from = [for (final d in drawn) d.index];
  final labels = _Labels();
  return TillBoardView(
    pages: [
      for (final d in drawn)
        TillBoardPage(
          name: d.page.name,
          cols: d.grid.cols,
          rows: d.grid.rows,
          cells: [
            for (final c in d.grid.cells)
              if (_fits(c, d.grid)) _cellOf(c, sold, from, labels),
          ],
        ),
    ],
  );
}
