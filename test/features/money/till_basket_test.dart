// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the basket's rules on their own, without a session: what a ring-up, a piece, a quantity and a removal make
// of the lines.
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_basket.dart';
import 'package:flutter_test/flutter_test.dart';

const _bottle = (itemId: 'dep', name: 'Deposit', unit: 'pc');

TillRingUp _ring(
  String quantity, {
  ({String itemId, String name, String unit})? deposit,
}) => (
  itemId: 'beer',
  name: 'Beer',
  unit: 'pc',
  quantity: quantity,
  ageConfirmed: null,
  askedMinor: null,
  deposit: deposit,
);

void main() {
  test(
    'a ring-up adds a line, then more on it; its deposit follows the quantity',
    () {
      final one = tillLinesWithItem(const [], _ring('1', deposit: _bottle))!;
      expect(
        [for (final l in one) '${l.itemId}:${l.quantity}'],
        ['beer:1', 'dep:1'],
      );
      final three = tillLinesWithItem(one, _ring('2', deposit: _bottle))!;
      expect(
        [for (final l in three) '${l.itemId}:${l.quantity}'],
        ['beer:3', 'dep:3'],
      );
    },
  );

  test('a new quantity carries the deposit; a removal takes it along', () {
    final lines = tillLinesWithItem(const [], _ring('1', deposit: _bottle))!;
    expect(
      [for (final l in tillLinesWithQuantity(lines, 0, '4')) l.quantity],
      ['4', '4'],
    );
    expect(tillLinesWithout(lines, 0), isEmpty);
    expect(
      [for (final l in tillLinesWithout(lines, 1)) l.itemId],
      ['beer'],
      reason: 'the deposit alone goes alone',
    );
  });

  test('a piece is sold once', () {
    final lines = tillLinesWithPiece(
      const [],
      itemId: 'ring',
      name: 'Ring',
      unit: 'pc',
      tag: 'T1',
    )!;
    expect(lines.single.pieces, ['T1']);
    expect(
      tillLinesWithPiece(
        lines,
        itemId: 'ring',
        name: 'Ring',
        unit: 'pc',
        tag: 'T1',
      ),
      isNull,
    );
    expect(
      tillLinesWithPiece(
        lines,
        itemId: 'ring',
        name: 'Ring',
        unit: 'pc',
        tag: 'T2',
      )!.single.pieces,
      ['T1', 'T2'],
    );
  });

  test('the key changes with what the server prices from', () {
    final a = tillLinesWithItem(const [], _ring('1'))!;
    final b = tillLinesWithItem(const [], _ring('2'))!;
    expect(tillLinesKey(a), isNot(tillLinesKey(b)));
    expect(tillLinesKey(a), tillLinesKey([...a]));
  });

  test('the line type is the one the till sends', () {
    expect(tillLinesWithItem(const [], _ring('1'))!.single, isA<TillLine>());
  });
}
