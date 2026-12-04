// SPDX-License-Identifier: AGPL-3.0-or-later
// #4600 -- the way the till is held is the layout's: chosen in the editor, kept when saved, the editor opens on it again,
// and a board takes the grids of that orientation (the shared fixture checks the board's C reads the same).
import 'package:deskilo/features/money/domain/till_board_bounds.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_editing.dart';
import 'package:flutter_test/flutter_test.dart';

TillLayout _layout({TillOrientation? held}) => TillLayout(
  name: 'Front',
  orientation: held,
  pages: [
    TillPage(
      name: 'Sale',
      grids: {
        for (final s in TillLayoutSize.values)
          s: const TillGrid(
            cols: 4,
            rows: 4,
            cells: [
              TillCell(
                kindWire: 'item_key',
                col: 0,
                row: 0,
                params: {'item_id': 'tea'},
              ),
            ],
          ),
      },
    ),
  ],
);

void main() {
  test('the orientation is written with the layout and read back; a layout without one reads as before', () {
    final wide = TillLayout.fromJson(
      _layout(held: TillOrientation.wide).toJson(),
      name: 'Front',
    );
    expect(wide.orientation, TillOrientation.wide);
    expect(_layout().toJson().containsKey('orientation'), isFalse);
    expect(
      TillLayout.fromJson(_layout().toJson(), name: 'Front').orientation,
      isNull,
    );
    expect(
      TillLayout.fromJson({
        ..._layout().toJson(),
        'orientation': 'sideways',
      }, name: 'Front').orientation,
      isNull,
    );
  });

  test('turned in the editor: the layout keeps it, a change to save', () {
    final edit = TillLayoutEditing()..loadedWith(draft: _layout());
    expect(edit.size, TillLayoutSize.phone);
    edit.turn(TillOrientation.wide);
    expect(edit.size, TillLayoutSize.phoneWide);
    expect(edit.layout!.orientation, TillOrientation.wide);
    expect(edit.dirty, isTrue);
    edit.replaceGrid(edit.grid!);
    expect(
      edit.layout!.orientation,
      TillOrientation.wide,
      reason: 'an edit keeps the orientation',
    );
  });

  test(
    'opened again, the editor shows the layout as it was held, for every size',
    () {
      final edit = TillLayoutEditing()
        ..loadedWith(draft: _layout(held: TillOrientation.wide));
      expect(edit.size, TillLayoutSize.phoneWide);
      expect(edit.dirty, isFalse);
      edit.showSize(TillLayoutSize.tablet);
      expect(edit.size, TillLayoutSize.tablet);
      final tall = TillLayoutEditing()
        ..loadedWith(published: _layout(held: TillOrientation.tall))
        ..showSize(TillLayoutSize.tablet);
      expect(tall.size, TillLayoutSize.tabletTall);
      expect(
        tall.layout!.orientation,
        TillOrientation.tall,
        reason: 'a published layout starts its draft held the same way',
      );
    },
  );

  test('a board takes the grids of the way the till is held', () {
    expect(tillBoardSizeOrder(_layout()), [
      TillLayoutSize.tablet,
      TillLayoutSize.phone,
      TillLayoutSize.desk,
    ]);
    expect(
      tillBoardSizeOrder(_layout(held: TillOrientation.wide)).first,
      TillLayoutSize.tablet,
    );
    expect(
      tillBoardSizeOrder(_layout(held: TillOrientation.wide))[1],
      TillLayoutSize.phoneWide,
    );
    expect(
      tillBoardSizeOrder(_layout(held: TillOrientation.tall)).first,
      TillLayoutSize.tabletTall,
    );
  });
}
