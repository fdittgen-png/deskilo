// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4600 -- till layouts in both orientations: a page may carry the phone turned wide and the tablet held tall. Both are
// optional: a window held the other way shows the turned grid where the page has one, and its usual grid otherwise, so
// a layout without them reads, saves and draws as before.
import 'dart:convert';

import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/domain/till_layout_edits.dart';
import 'package:deskilo/features/money/domain/till_layout_templates.dart';
import 'package:flutter_test/flutter_test.dart';

TillGrid _g(int cols, int rows, [List<TillCell> cells = const []]) =>
    TillGrid(cols: cols, rows: rows, cells: cells);

void main() {
  final phone = _g(4, 8),
      phoneWide = _g(8, 4),
      tablet = _g(8, 6),
      tabletTall = _g(6, 8),
      desk = _g(12, 6);
  final old = {
    TillLayoutSize.phone: phone,
    TillLayoutSize.tablet: tablet,
    TillLayoutSize.desk: desk,
  };
  final both = {
    ...old,
    TillLayoutSize.phoneWide: phoneWide,
    TillLayoutSize.tabletTall: tabletTall,
  };

  test('the phone and the tablet turn; the desk is only wide', () {
    expect(
      TillLayoutSize.phone.held(TillOrientation.wide),
      TillLayoutSize.phoneWide,
    );
    expect(
      TillLayoutSize.tablet.held(TillOrientation.tall),
      TillLayoutSize.tabletTall,
    );
    expect(TillLayoutSize.desk.held(TillOrientation.tall), TillLayoutSize.desk);
    expect(
      TillLayoutSize.phoneWide.held(TillOrientation.tall),
      TillLayoutSize.phone,
    );
    expect(
      [for (final s in TillLayoutSize.values) s.base],
      [
        TillLayoutSize.phone,
        TillLayoutSize.tablet,
        TillLayoutSize.desk,
        TillLayoutSize.phone,
        TillLayoutSize.tablet,
      ],
    );
  });

  test('a layout without turned grids shows what it showed, whichever way the window is held', () {
    expect(tillWindowGrid(old, width: 390, height: 844), same(phone));
    expect(
      tillWindowGrid(old, width: 844, height: 390),
      same(phone),
      reason: 'a phone held wide: its phone grid, as before',
    );
    expect(
      tillWindowGrid(old, width: 1024, height: 1366),
      same(tablet),
      reason: 'a tablet held tall: its tablet grid',
    );
    expect(tillWindowGrid(old, width: 1440, height: 900), same(desk));
  });

  test("a window held the other way shows the page's turned grid", () {
    expect(tillWindowGrid(both, width: 844, height: 390), same(phoneWide));
    expect(tillWindowGrid(both, width: 390, height: 844), same(phone));
    expect(tillWindowGrid(both, width: 1024, height: 1366), same(tabletTall));
    expect(tillWindowGrid(both, width: 1366, height: 1024), same(tablet));
    expect(
      tillWindowGrid(both, width: 1440, height: 2000),
      same(desk),
      reason: 'the desk is only wide',
    );
  });

  test("a size the page lacks gives way to the largest one below it, turned where it can be", () {
    expect(
      tillWindowGrid(
        {TillLayoutSize.phone: phone, TillLayoutSize.phoneWide: phoneWide},
        width: 1440,
        height: 900,
      ),
      same(phoneWide),
    );
    expect(
      tillWindowGrid({TillLayoutSize.desk: desk}, width: 390, height: 844),
      same(desk),
      reason: 'none below: its first',
    );
  });

  test('a grid turned: columns become rows, each cell placed again at its own span where it fits', () {
    const basket = TillCell(
      kindWire: 'basket',
      col: 0,
      row: 0,
      colSpan: 4,
      rowSpan: 5,
    );
    const total = TillCell(
      kindWire: 'total_display',
      col: 4,
      row: 0,
      colSpan: 4,
      params: {'x': 1},
    );
    final t = turnTillGrid(_g(8, 6, const [basket, total]));
    expect([t.cols, t.rows], [6, 8]);
    expect(
      [
        for (final c in t.cells)
          (c.kindWire, c.col, c.row, c.colSpan, c.rowSpan),
      ],
      [('basket', 0, 0, 4, 5), ('total_display', 0, 5, 4, 1)],
    );
    expect(t.cells.last.params, {'x': 1}, reason: 'a cell keeps what it holds');
  });

  for (final template in TillLayoutTemplate.values) {
    test(
      'the ${template.wire} template turned is a layout the server takes',
      () {
        final page = template.build('L', pageName: (_) => 'P').pages.first;
        final turned = {
          ...page.grids,
          TillLayoutSize.phoneWide: tillEditGrid(
            page,
            TillLayoutSize.phoneWide,
          )!,
          TillLayoutSize.tabletTall: tillEditGrid(
            page,
            TillLayoutSize.tabletTall,
          )!,
        };
        expect(
          validateTillLayout(
            TillLayout(
              name: 'L',
              pages: [TillPage(name: 'P', grids: turned)],
            ),
            maxCells: 1000,
          ),
          isEmpty,
        );
      },
    );
  }

  test("the editor shows a turned grid not laid out yet from the usual one, the page's own once it has one", () {
    final page = TillPage(name: 'Sale', grids: old);
    expect(
      tillEditGrid(page, TillLayoutSize.tabletTall)!.toJson(),
      turnTillGrid(tablet).toJson(),
    );
    expect(
      tillEditGrid(
        TillPage(name: 'Sale', grids: both),
        TillLayoutSize.tabletTall,
      ),
      same(tabletTall),
    );
    expect(tillEditGrid(page, TillLayoutSize.desk), same(desk));
    expect(
      tillEditGrid(
        TillPage(name: 'Sale', grids: {TillLayoutSize.desk: desk}),
        TillLayoutSize.phoneWide,
      ),
      isNull,
    );
  });

  test('the turned grids are stored under their own words, and read back; a layout without them stores none', () {
    final layout = TillLayout(
      name: 'L',
      pages: [TillPage(name: 'Sale', grids: both)],
    );
    final json =
        jsonDecode(jsonEncode(layout.toJson())) as Map<String, Object?>;
    final grids = ((json['pages']! as List).single as Map)['grids'] as Map;
    expect(grids.keys.toSet(), {
      'phone',
      'tablet',
      'desk',
      'phone_wide',
      'tablet_tall',
    });
    expect(
      TillLayout.fromJson(json, name: 'L').pages.single.grids.keys.toSet(),
      TillLayoutSize.values.toSet(),
    );
    final plain = TillLayout(
      name: 'L',
      pages: [TillPage(name: 'Sale', grids: old)],
    ).toJson();
    expect(
      ((plain['pages']! as List).single as Map)['grids'] as Map,
      hasLength(3),
    );
  });

  test('a turned grid is checked like the others', () {
    const outside = TillCell(
      kindWire: 'basket',
      col: 5,
      row: 0,
      colSpan: 2,
      rowSpan: 3,
    );
    final problems = validateTillLayout(
      TillLayout(
        name: 'L',
        pages: [
          TillPage(
            name: 'Sale',
            grids: {
              ...old,
              TillLayoutSize.tabletTall: _g(6, 8, const [outside]),
            },
          ),
        ],
      ),
      maxCells: 100,
    );
    expect(problems.map((p) => (p.code, p.size)), [
      (TillLayoutProblemCode.outsideGrid, TillLayoutSize.tabletTall),
    ]);
  });
}
