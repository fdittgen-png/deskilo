// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4452 -- how much of a published till layout a till board draws. A board draws at most [TillBoardBounds.maxPages]
// pages and [TillBoardBounds.maxKeys] keys a page (firmware/till/main/board_layout.h, mirrored_bounds_test); a layout
// past either is refused by the board whole, and it keeps the layout it had. The app says so before a board does: in
// the layout editor of a till with a board, and on the board's card. The same rule as the board's reader and
// contracts/embedded_till/v1/fixtures/layout_cases.json.
import 'till_layout.dart';

/// What a till board draws of a layout, at most.
abstract final class TillBoardBounds {
  /// The pages a board draws (BL_MAX_PAGES).
  static const int maxPages = 6;

  /// The keys of one page's grid a board draws (BL_MAX_CELLS).
  static const int maxKeys = 24;

  /// A grid wider or taller than this is not drawn: its page is left out and does not count (BL_MAX_GRID).
  static const int maxGridSide = 12;
}

/// Which ceiling a layout is past.
enum TillBoardOver { pages, keys }

/// The sizes in the order a board takes them, by the way the layout says the till is held (#4600). A board's screen is a
/// phone's (480 or 170 pixels wide), so it draws the phone's grid the owner laid out: as it is, or turned wide when the
/// layout is held wide; the tablet's and the desk's only where the phone has nothing to sell. The board's C reads the
/// same lists.
List<TillLayoutSize> _sizesFor(TillOrientation? held) => switch (held) {
  null => const [TillLayoutSize.phone, TillLayoutSize.tablet, TillLayoutSize.desk],
  TillOrientation.wide => const [TillLayoutSize.phoneWide, TillLayoutSize.phone, TillLayoutSize.tablet, TillLayoutSize.desk],
  TillOrientation.tall => const [TillLayoutSize.phone, TillLayoutSize.tabletTall, TillLayoutSize.tablet, TillLayoutSize.desk],
};

bool _sells(TillWidgetKind k) =>
    k == TillWidgetKind.itemKey || k == TillWidgetKind.categoryKey;

/// The sizes in the order a board takes them for [layout]: a size laid out with nothing to sell gives way to the first
/// one that sells.
List<TillLayoutSize> tillBoardSizeOrder(TillLayout layout) {
  final sizes = _sizesFor(layout.orientation);
  final first = sizes.indexWhere(
    (s) => layout.pages.any(
      (p) => p.grids[s]?.cells.any((c) => _sells(c.kind)) ?? false,
    ),
  );
  return [
    for (var k = 0; k < sizes.length; k++)
      sizes[(first.clamp(0, sizes.length - 1) + k) % sizes.length],
  ];
}

/// The grid a board draws of [page], or null when it draws none (the page is left out).
TillGrid? tillBoardGrid(TillPage page, List<TillLayoutSize> order) {
  final grid = [for (final s in order) page.grids[s]].nonNulls.firstOrNull;
  if (grid == null || grid.cols < 1 || grid.rows < 1) return null;
  return grid.cols > TillBoardBounds.maxGridSide ||
          grid.rows > TillBoardBounds.maxGridSide
      ? null
      : grid;
}

/// The ceiling [layout] is past for a till board, or null when a board draws it.
TillBoardOver? tillBoardOver(TillLayout layout) {
  final order = tillBoardSizeOrder(layout);
  var drawn = 0;
  for (final page in layout.pages) {
    final grid = tillBoardGrid(page, order);
    if (grid == null) continue;
    if (drawn >= TillBoardBounds.maxPages) return TillBoardOver.pages;
    if (grid.cells.length > TillBoardBounds.maxKeys) return TillBoardOver.keys;
    drawn++;
  }
  return null;
}
