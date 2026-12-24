// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Items at the same time never cover each other, whatever is drawn, and those that only touch stand under one another.
import 'dart:math';

import 'package:schedule_board_core/schedule_board_core.dart';
import 'package:test/test.dart';

void main() {
  test('items that only touch stand under one another', () {
    expect(packColumns([(from: 540, to: 600), (from: 600, to: 660)]), [
      (column: 0, columns: 1, span: 1),
      (column: 0, columns: 1, span: 1),
    ]);
  });

  test('overlapping items share the width, and one takes the room left beside it', () {
    // a long one, two short ones beside it one after the other, and a third column needed only at the end
    final slots = packColumns([(from: 0, to: 100), (from: 0, to: 40), (from: 50, to: 100), (from: 60, to: 90)]);
    expect(slots, [
      (column: 0, columns: 3, span: 1),
      (column: 1, columns: 3, span: 2),
      (column: 1, columns: 3, span: 1),
      (column: 2, columns: 3, span: 1),
    ]);
  });

  test('a short item is packed at the length it is drawn', () {
    expect(packRows([(from: 0, to: 5), (from: 10, to: 60)]), [0, 0]);
    expect(packRows([(from: 0, to: 5), (from: 10, to: 60)], atLeast: 20), [0, 1]);
  });

  test('no two items ever cover each other, whatever is drawn', () {
    final random = Random(7);
    for (var round = 0; round < 200; round++) {
      final stretches = [
        for (var i = 0; i < 12; i++)
          if (random.nextInt(90) case final from) (from: from, to: from + random.nextInt(30)),
      ];
      final slots = packColumns(stretches, atLeast: 5);
      for (var a = 0; a < slots.length; a++) {
        expect(slots[a].column + slots[a].span, lessThanOrEqualTo(slots[a].columns));
        for (var b = 0; b < a; b++) {
          num end(int i) => max(stretches[i].to, stretches[i].from + 5);
          final meet = stretches[a].from < end(b) && stretches[b].from < end(a);
          final beside =
              slots[a].column + slots[a].span <= slots[b].column || slots[b].column + slots[b].span <= slots[a].column;
          expect(!meet || beside && slots[a].columns == slots[b].columns, isTrue, reason: 'round $round: $a and $b');
        }
      }
    }
  });
}
