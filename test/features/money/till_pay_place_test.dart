// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the payment of a laid-out till stands: in the layout as long as it is whole in sight, else in the bar; what is then
// left out of the grid, what the till says is in sight, and how much room each tool of a layout needs.
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/domain/till_pay_place.dart';
import 'package:deskilo/features/money/domain/till_tool_room.dart';
import 'package:flutter_test/flutter_test.dart';

/// A cell of [kind], one row high unless [rows] says more.
TillCell _tool(TillWidgetKind kind, int col, int row, {int cols = 1, int rows = 1}) =>
    TillCell(kindWire: kind.wire, col: col, row: row, colSpan: cols, rowSpan: rows);

/// The key of the function [f].
TillCell _fn(TillFunction f, int col, int row) =>
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: col, row: row, params: {tillCellFunctionParam: f.wire});

/// The key of an item.
TillCell _item(int col, int row) => TillCell(kindWire: TillWidgetKind.itemKey.wire, col: col, row: row, params: tillItemKeyParams('i-$col-$row', 'Item'));

/// A page of [cells], the same at every size.
TillPage _page(String name, List<TillCell> cells, int rows) =>
    TillPage(name: name, grids: {for (final s in TillLayoutSize.values) s: TillGrid(cols: 4, rows: rows, cells: cells)});

/// A layout of one page, the same at every size.
TillLayout _layout(List<TillCell> cells, {int rows = 4, List<TillPage>? pages}) {
  return TillLayout(name: 'Front', pages: pages ?? [_page('Sale', cells, rows)]);
}

final _whole = [
  for (var c = 0; c < 4; c++) _item(c, 0),
  _tool(TillWidgetKind.totalDisplay, 0, 2, cols: 2),
  _fn(TillFunction.payCash, 0, 3),
  _fn(TillFunction.payCard, 1, 3),
  _fn(TillFunction.nextCustomer, 2, 3),
];

/// The rule for [layout] on a phone held upright with [room] for its keys.
bool _inBar(TillLayout layout, double room, {double above = 0, double rowHeight = 72}) =>
    tillPaysInBar(layout, width: 390, height: 844, room: room, rowHeight: rowHeight, above: (_) => above);

void main() {
  test('a layout whose keys all fit keeps its total and its pay keys', () {
    final layout = _layout(_whole);
    expect(_inBar(layout, 4 * 72), isFalse);
    expect(_inBar(layout, 4 * 72 - 1), isTrue, reason: 'one pixel too few: the payment would scroll');
    expect(_inBar(layout, 4 * 72, above: 1), isTrue, reason: 'the tabs and the scan field take their room too');
    expect(_inBar(layout, 4 * 72, rowHeight: 80), isTrue, reason: 'larger words, higher rows');
  });

  test('a layout that takes no payment itself leaves it to the bar, also one whose basket cell is too low for it', () {
    expect(_inBar(_layout([_item(0, 0)]), 900), isTrue);
    expect(_inBar(_layout([_item(0, 0), _tool(TillWidgetKind.basket, 1, 0, cols: 3, rows: 2)]), 900), isTrue);
    expect(_inBar(_layout([_item(0, 0), _tool(TillWidgetKind.basket, 1, 0, cols: 3, rows: 7)], rows: 7), 900), isFalse);
  });

  test('every page counts: the payment does not move as the cashier turns the page', () {
    expect(_inBar(_layout(const [], pages: [_page('Sale', _whole, 4), _page('Food', _whole, 4)]), 4 * 72), isFalse);
    expect(_inBar(_layout(const [], pages: [_page('Sale', _whole, 4), _page('Food', _whole, 6)]), 4 * 72), isTrue);
  });

  test('the bar takes the total and the pay keys out of what the layout shows, and nothing else', () {
    final layout = _layout(_whole);
    final kept = TillInSight.of(layout, width: 390, height: 844, paysInBar: false);
    expect(kept.has(TillWidgetKind.totalDisplay), isTrue);
    expect(kept.has(TillFunction.payCash), isTrue);
    final barred = TillInSight.of(layout, width: 390, height: 844, paysInBar: true);
    expect([for (final e in [TillWidgetKind.totalDisplay, TillFunction.payCash, TillFunction.payCard]) barred.has(e)], [false, false, false]);
    expect(kept, TillInSight.of(layout, width: 390, height: 844, paysInBar: false), reason: 'the same is told once');
    expect(kept, isNot(barred));
  });

  test('the grid closes the rows only the payment filled; the cells keep their place in the list', () {
    final grid = TillGrid(cols: 4, rows: 4, cells: [
      _fn(TillFunction.payCash, 0, 0),
      _item(0, 1),
      _item(1, 2),
      _tool(TillWidgetKind.totalDisplay, 2, 2),
      _fn(TillFunction.payCard, 0, 3),
    ]);
    final drawn = tillDrawnGrid(grid, paysInBar: true);
    expect(drawn.rows, 2);
    expect([for (final c in drawn.cells) (c.index, c.cell.col, c.cell.row)], [(1, 0, 0), (2, 1, 1)]);
    final asPlaced = tillDrawnGrid(grid, paysInBar: false);
    expect(asPlaced.rows, 4);
    expect([for (final c in asPlaced.cells) c.index], [0, 1, 2, 3, 4]);
  });

  test('a tool is shown where its keys are large enough for a finger, on two ways to stand', () {
    bool fits(TillWidgetKind kind, double w, double h, {bool phone = true, double text = 1}) =>
        tillToolFits(tillToolNeeds(kind, phone: phone, text: text), (width: w, height: h));
    expect(fits(TillWidgetKind.keypad, 183, 212), isFalse, reason: 'three rows of a phone: keys of 35');
    expect(fits(TillWidgetKind.keypad, 183, 284), isTrue);
    expect(fits(TillWidgetKind.calculator, 183, 284), isFalse);
    expect(fits(TillWidgetKind.calculator, 366, 284), isTrue, reason: 'as wide as the phone: its buttons stand beside the keys');
    expect(fits(TillWidgetKind.calculator, 300, 212, phone: false), isTrue, reason: 'a tablet keeps what it showed');
    expect(fits(TillWidgetKind.customerNote, 183, 68), isFalse);
    expect(fits(TillWidgetKind.itemKey, 10, 10), isTrue, reason: 'a key is no tool');
  });
}
