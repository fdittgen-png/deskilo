// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How many codes of the customer a quantity needs, what is read of them, and what is sent.
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// What [quantity] of a line needs whose unit bears [perUnit] codes: a number, 'part' or 'untold'.
Object _need(String perUnit, String quantity) => switch (UnitCodesAsked(codesPerUnit: _q(perUnit)).neededFor(_q(quantity))) {
  UnitCodesCounted(:final count) => count,
  UnitCodesOfPart() => 'part',
  UnitCodesUntold() => 'untold',
};

void main() {
  test('the need follows the quantity; a part of a unit and a rounded factor are told apart', () {
    expect(_need('1', '3'), 3);
    expect(_need('12', '2'), 24);
    expect(_need('12', '0.5'), 6);
    expect(_need('1', '0.5'), 'part');
    expect(_need('0.25', '4'), 1);
    expect(_need('0.333333', '3'), 'untold', reason: 'a third, rounded: the server divides exactly');
    expect(_need('0.333333', '1'), 'part', reason: 'no whole number is near');
  });

  test('the facts read what a line asks and what left; without the keys there is neither', () {
    final facts = DeliveryFacts.fromJson(const {
      'unit_codes': {
        'l1': {'codes_per_unit': '12', 'unit': 'piece'},
      },
      'delivered_unit_codes': {
        'l1': [
          {'delivery_id': 'd1', 'delivered_on': '2026-12-20', 'codes': ['A', 'B']},
          {'delivery_id': 'd2', 'delivered_on': '2026-12-21', 'codes': ['C']},
        ],
      },
    });
    expect(facts.unitCodes['l1']!.codesPerUnit, _q('12'));
    expect(facts.unitCodes['l1']!.unit, 'piece');
    expect(facts.codesOn('d1', 'l1'), ['A', 'B']);
    expect(facts.codesOn('d2', 'l1'), ['C']);
    expect(facts.codesOn('d1', 'l2'), isEmpty);
    expect(facts.needsUnitCodes(['l1']), isTrue);
    expect(facts.needsUnitCodes(['l2']), isFalse);
    expect(DeliveryFacts.fromJson(const <String, Object?>{}).unitCodes, isEmpty);
  });

  test('a list is several codes, blank lines are none, and a code twice or too long is marked where it stands', () {
    final long = 'x' * 97;
    final entries = UnitCodeEntries()
      ..take('l1', 'A')
      ..take('l1', ' B \r\n\nC\n')
      ..take('l2', 'B')
      ..take('l2', long);
    expect(entries.of('l1'), ['A', 'B', 'C']);
    expect(entries.problems(['l1', 'l2']), {
      (lineId: 'l2', index: 0): UnitCodeProblem.twice,
      (lineId: 'l2', index: 1): UnitCodeProblem.tooLong,
    });
    expect(entries.problems(['l1']), isEmpty, reason: 'the other line does not leave now');
    entries.dropAt('l1', 1);
    expect(entries.of('l1'), ['A', 'C']);
  });

  test('what is sent carries the codes, so that other codes are another request', () {
    final lines = {'l1': _q('2')};
    expect(deliveryLinesJson(lines), [
      {'line_id': 'l1', 'quantity': '2'},
    ]);
    expect(deliveryLinesJson(lines, const {}, const {'l1': ['A', 'B']}), [
      {'line_id': 'l1', 'quantity': '2', 'unit_codes': ['A', 'B']},
    ]);
    expect(const DeliveryExtras(unitCodes: {'l1': ['A']}).isEmpty, isFalse);
  });
}
