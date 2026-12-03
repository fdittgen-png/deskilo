// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4452 -- what a till board draws of a layout, at most, as the app says it: six drawable pages and twenty-four keys a
// page; one more of either is past the board, and a page the board leaves out does not count. The board's own reader
// is held to the same edges by contracts/embedded_till/v1/fixtures/layout_cases.json.
import 'package:deskilo/features/money/domain/till_board_bounds.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:flutter_test/flutter_test.dart';

TillPage _page(
  String name, {
  int keys = 1,
  int cols = 6,
  int rows = 6,
  TillLayoutSize size = TillLayoutSize.tablet,
}) => TillPage(
  name: name,
  grids: {
    size: TillGrid(
      cols: cols,
      rows: rows,
      cells: [
        for (var k = 0; k < keys; k++)
          TillCell(kindWire: 'basket', col: k % cols, row: k ~/ cols),
      ],
    ),
  },
);

TillLayout _layout(List<TillPage> pages) =>
    TillLayout(name: 'Front counter', pages: pages);

void main() {
  test('six pages and twenty-four keys a page are drawn', () {
    expect(
      tillBoardOver(
        _layout([
          for (var p = 0; p < 5; p++) _page('P$p'),
          _page('Keys', keys: 24),
        ]),
      ),
      isNull,
    );
  });

  test('a seventh page is past the board', () {
    expect(
      tillBoardOver(_layout([for (var p = 0; p < 7; p++) _page('P$p')])),
      TillBoardOver.pages,
    );
  });

  test('a twenty-fifth key on a page is past the board', () {
    expect(
      tillBoardOver(_layout([_page('P0'), _page('Keys', keys: 25)])),
      TillBoardOver.keys,
    );
  });

  test('a page the board leaves out (its grid too wide) does not count', () {
    final wide = _page('Wide', cols: TillBoardBounds.maxGridSide + 1, keys: 30);
    expect(
      tillBoardOver(_layout([for (var p = 0; p < 6; p++) _page('P$p'), wide])),
      isNull,
    );
  });

  test('the grid the board takes is the tablet one, else the phone one', () {
    final phoneOnly = _page('Phone', size: TillLayoutSize.phone, keys: 25);
    expect(tillBoardOver(_layout([phoneOnly])), TillBoardOver.keys);
  });
}
