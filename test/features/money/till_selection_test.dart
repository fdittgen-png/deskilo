// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the line the till's tools work on: the one the cashier touched, else the last one rung up, never a deposit that
// came with an item (the calculator once set a syrup's bottle deposit instead of the syrup); an empty basket has none.
import 'package:deskilo/features/money/domain/till_line.dart';
import 'package:deskilo/features/money/presentation/till_selection.dart';
import 'package:flutter_test/flutter_test.dart';

const _milk = TillLine(itemId: 'demo-item-milk', name: 'Oat milk', quantity: '1', unit: 'l');
const _syrup = TillLine(itemId: 'demo-item-syrup', name: 'Syrup', quantity: '1', unit: 'l');
const _bottle = TillLine(itemId: 'demo-item-bottle', name: 'Bottle deposit', quantity: '1', unit: 'piece', depositFor: 'demo-item-syrup');

void main() {
  test('the last line rung up is the target, and a deposit that came with an item is passed over', () {
    final selection = TillSelection();
    addTearDown(selection.dispose);
    expect(selection.targetIn(const [_milk]), 0);
    expect(selection.targetIn(const [_milk, _syrup, _bottle]), 1, reason: 'the syrup, not its bottle');
    expect(selection.targetIn(const []), -1);
  });

  test('a touched line is the target while the basket is what it was', () {
    final selection = TillSelection();
    addTearDown(selection.dispose);
    selection.select(0, const [_milk, _syrup, _bottle]);
    expect(selection.targetIn(const [_milk, _syrup, _bottle]), 0);
    expect(selection.targetIn(const [_syrup, _bottle]), 0, reason: 'the basket changed: the touch lapses, the syrup is the last item');
  });
}
