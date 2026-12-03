// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4455 terminal_layout_preview -- what a till board does with each key of a published layout, as the app previews it:
// it runs an item still sold, a category key that opens a drawn page, Take cash, Next customer, Quantity, the keypad,
// the basket and the total; it greys out an item no longer sold, a category key opening no drawn page and any key it
// does not run yet. The drawing itself is held to the board's C by the contract's layout cases.
import 'package:deskilo/features/money/domain/till_board_bounds.dart';
import 'package:deskilo/features/money/domain/till_board_view.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:flutter_test/flutter_test.dart';

TillCell _key(String kind, int col, int row, [Map<String, Object?> params = const {}]) =>
    TillCell(kindWire: kind, col: col, row: row, params: params);

TillPage _page(String name, List<TillCell> cells) => TillPage(
  name: name,
  grids: {TillLayoutSize.tablet: TillGrid(cols: 8, rows: 6, cells: cells)},
);

void main() {
  final layout = TillLayout(
    name: 'Front counter',
    pages: [
      _page('Sale', [
        _key('item_key', 0, 0, {'item_id': 'tea'}),
        _key('item_key', 1, 0, {'item_id': 'gone'}),
        _key('category_key', 2, 0, {'label': 'Cakes', 'page': 1}),
        _key('category_key', 3, 0, {'label': 'Nowhere', 'page': 7}),
        _key('function_key', 4, 0, {'function': 'pay_cash'}),
        _key('function_key', 5, 0, {'function': 'pay_card'}),
        _key('calculator', 0, 1),
        _key('basket', 4, 2),
      ]),
      _page('Cakes', [_key('item_key', 0, 0, {'item_id': 'cake'})]),
    ],
  );

  test('each key runs, or is greyed out with its reason', () {
    final view = tillBoardViewOf(layout, {'tea', 'cake'});
    expect(view.over, isNull);
    expect(view.sells, isTrue);
    expect([for (final c in view.pages.first.cells) c.state], [
      TillBoardKey.runs,
      TillBoardKey.itemGone,
      TillBoardKey.runs,
      TillBoardKey.noPage,
      TillBoardKey.runs,
      TillBoardKey.appOnly,
      TillBoardKey.appOnly,
      TillBoardKey.runs,
    ]);
    expect(view.pages.first.cells[2].page, 1, reason: 'the category key opens the page as the board draws it');
    expect(view.greyed.length, 4);
  });

  test('a layout whose items are all gone sells nothing on the board', () {
    final view = tillBoardViewOf(TillLayout(name: 'x', pages: [_page('Sale', [_key('item_key', 0, 0, {'item_id': 'gone'})])]), const {});
    expect(view.sells, isFalse);
  });

  test('past the ceiling, no page and the ceiling named', () {
    final pages = [for (var p = 0; p < TillBoardBounds.maxPages + 1; p++) _page('P$p', [_key('basket', 0, 0)])];
    final view = tillBoardViewOf(TillLayout(name: 'x', pages: pages), const {});
    expect([view.pages, view.over], [isEmpty, TillBoardOver.pages]);
  });
}
