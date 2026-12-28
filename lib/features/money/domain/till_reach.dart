// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a cashier can really ring up on a till's layout. Every page of a layout has its tab on the till, so every page is
// reached; what counts is the grid the page shows at the size of the window, and whether the item behind a key can be
// sold. counter_board_catalogue_v1 keeps the same rule for the boards.
import 'counter_till.dart';
import 'till_layout.dart';

/// The ids of those of [keys] that can be rung up on page [page] of [layout] on a window of [width] x [height].
Set<String> tillPageItems(TillLayout layout, int page, Iterable<TillKey> keys, {required double width, required double height}) {
  final grids = layout.pages[page].grids;
  if (grids.isEmpty) return const {};
  final placed = {for (final c in tillWindowGrid(grids, width: width, height: height).cells) ?c.itemId};
  return {for (final k in keys) if (k.canBeSold && placed.contains(k.id)) k.id};
}

/// The ids of those of [keys] that can be rung up on [layout] on a window of [width] x [height], each once.
Set<String> tillReachableItems(TillLayout layout, Iterable<TillKey> keys, {required double width, required double height}) => {
  for (var p = 0; p < layout.pages.length; p++) ...tillPageItems(layout, p, keys, width: width, height: height),
};

/// The items the till sells with [layout] on a window of [width] x [height]: those it reaches, or, where it reaches none
/// or there is no layout, those of [keys] that can be sold, each with a key made from the item.
Set<String> tillItemsForSale(TillLayout? layout, Iterable<TillKey> keys, {required double width, required double height}) {
  final reached = layout == null ? const <String>{} : tillReachableItems(layout, keys, width: width, height: height);
  return reached.isNotEmpty ? reached : {for (final k in keys) if (k.canBeSold) k.id};
}

/// Whether a page of [layout] shows a cell of [kind] on a window of [width] x [height].
bool tillReachesKind(TillLayout layout, TillWidgetKind kind, {required double width, required double height}) => layout.pages.any(
  (p) => p.grids.isNotEmpty && tillWindowGrid(p.grids, width: width, height: height).cells.any((c) => c.kind == kind),
);

/// What a page with no item to ring up is to the cashier.
enum TillEmptyPage {
  /// Its items are placed at another screen size only.
  otherSize,

  /// A category that has no item at any size.
  noItem,
}

/// What page [page] of [layout] lacks on a window of [width] x [height], or null: a page with an item, one that leads to
/// other pages, and one with tools only that no category key opens have nothing to explain.
TillEmptyPage? tillEmptyPage(TillLayout layout, int page, Iterable<TillKey> keys, {required double width, required double height}) {
  if (tillPageItems(layout, page, keys, width: width, height: height).isNotEmpty) return null;
  final grids = layout.pages[page].grids;
  if (grids.isEmpty) return TillEmptyPage.noItem;
  final cells = tillWindowGrid(grids, width: width, height: height).cells;
  if (cells.any((c) => c.targetPage != null)) return null;
  final sold = {for (final k in keys) if (k.canBeSold) k.id};
  if (grids.values.any((g) => g.cells.any((c) => sold.contains(c.itemId)))) return TillEmptyPage.otherSize;
  final opened = layout.pages.any((p) => p.grids.values.any((g) => g.cells.any((c) => c.targetPage == page)));
  return opened || cells.isEmpty ? TillEmptyPage.noItem : null;
}
