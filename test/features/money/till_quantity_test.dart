// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the quantity a till accepts: an exact decimal above zero, a comma read as a point, at most six decimals and
// twelve integer digits; the sum of two is exact.
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_basket.dart';
import 'package:deskilo/features/money/domain/till_quantity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a comma is read as a point, and the trailing zeros are dropped', () => expect(tillQuantityOf('0,350'), '0.35'));
  test('six decimals are kept', () => expect(tillQuantityOf('1.123456'), '1.123456'));
  test('seven decimals are refused', () => expect(tillQuantityOf('1.1234567'), isNull));
  test('zero and nothing are refused', () {
    expect(tillQuantityOf('0'), isNull);
    expect(tillQuantityOf('0.000'), isNull);
    expect(tillQuantityOf(''), isNull);
    expect(tillQuantityOf('-1'), isNull);
    expect(tillQuantityOf('abc'), isNull);
  });
  test('twelve integer digits are kept, thirteen are refused', () {
    expect(tillQuantityOf('999999999999'), '999999999999');
    expect(tillQuantityOf('1000000000000'), isNull);
  });
  test('the sum of two quantities is exact', () => expect(tillQuantitySum('0.1', '0.2'), '0.3'));
  test('the suggested cash is the amount and the next whole 1-2-5 steps of the currency, from its decimals', () {
    expect(tillCashSuggestions(1340, minorDigits: 2), [1340, 1400, 1500, 2000]);
    expect(tillCashSuggestions(210, minorDigits: 2), [210, 300, 400, 500]);
    // a currency without decimals steps in its own whole units
    expect(tillCashSuggestions(1340, minorDigits: 0), [1340, 1350, 1400, 1500]);
    // #4511 -- with the currency's notes, the total rounded up to each note
    expect(tillCashSuggestions(1340, minorDigits: 2, notes: const [500, 1000, 2000, 5000]), [1340, 1500, 2000, 5000]);
    expect(tillCashSuggestions(0, minorDigits: 2), isEmpty);
  });
  // #4574 -- a weighed item sold by price: the server computes the same (pgTAP 661)
  test('the amount asked gives the fewest decimals whose line comes to it, in a currency of 0, 2 or 3 decimals', () {
    expect(tillQuantityForAmount(2400, 500), '0.2083', reason: '5.00 of a 24.00 cheese');
    expect(tillLineAmount(2400, '0.2083'), 500);
    expect(tillQuantityForAmount(210, 420), '2', reason: 'a multiple is a whole quantity');
    expect(tillQuantityForAmount(3000, 1000), '0.3333', reason: 'no decimals: 1000 of a 3000 item');
    expect(tillQuantityForAmount(4500, 1000), '0.2222', reason: 'three decimals: 1.000 of a 4.500 item');
    expect(tillLineAmount(4500, '0.2222'), 1000);
  });

  test('an amount no weight comes to exactly takes six decimals, its line the nearest; nothing asked is no quantity', () {
    final q = tillQuantityForAmount(30000000, 100);
    expect(q, '0.000003');
    expect(tillLineAmount(30000000, q!), 90, reason: 'the till states the amount the weight comes to');
    expect(tillQuantityForAmount(2400, 0), isNull);
    expect(tillQuantityForAmount(0, 500), isNull);
    expect(tillQuantityForAmount(300000000, 1), isNull, reason: 'six decimals hold no weight of it');
  });

  // #4942 -- the bounds hold after every step: an exact reference is BigInt arithmetic on the same texts
  group('the bounds after a sum or a product (#4942)', () {
    test('a sum that leaves twelve whole digits is refused, never wrapped', () {
      expect(tillQuantitySum('999999999999', '1'), isNull);
      expect(tillQuantitySum('999999999999.999999', '0.000001'), isNull, reason: 'the largest quantity plus one millionth');
      expect(tillQuantitySum('999999999998.999999', '0.000001'), '999999999999');
      expect(tillQuantitySum('0', '0'), isNull, reason: 'zero is not a quantity');
      expect(tillQuantitySum('0.1', '0.2'), '0.3');
    });

    test('a line is rounded half up once, away from zero, from the exact product', () {
      expect(tillLineAmount(1, '0.5'), 1, reason: 'half a cent goes up');
      expect(tillLineAmount(1, '0.499999'), 0);
      expect(tillLineAmount(-1, '0.5'), -1, reason: 'a half goes away from zero, as the server rounds');
      expect(tillLineAmount(333, '0.35'), 117);
    });

    test('a large intermediate does not wrap: the exact amount, or a refusal above what an amount holds', () {
      // 10 000 000 000 units at 1000 minor: the product in millionths is 10^19, past a signed 64-bit int
      expect(tillLineAmount(1000, '10000000000'), 10000000000000);
      expect(tillLineAmount(tillAmountMax, '1'), tillAmountMax);
      expect(tillLineAmount(tillAmountMax, '1.000001'), isNull, reason: 'above 2^53 - 1 is refused, not rounded');
      final exact = BigInt.from(999999) * BigInt.parse('999999999999');
      expect(tillLineAmount(999999, '999999999999'), exact > BigInt.from(tillAmountMax) ? isNull : exact.toInt());
    });

    test('amounts are summed exactly, and a total above what an amount holds is refused', () {
      expect(tillAmountSum([1, 2, 3]), 6);
      expect(tillAmountSum([tillAmountMax, 0]), tillAmountMax);
      expect(tillAmountSum([tillAmountMax, 1]), isNull);
      expect(tillAmountSum(const []), 0);
    });

    TillRingUp ring(String quantity) => (itemId: 'flour', name: 'Flour', unit: 'kg', quantity: quantity, ageConfirmed: null, askedMinor: null, deposit: null);

    test('a weighed item added past the largest quantity leaves the basket as it was', () {
      final basket = tillLinesWithItem(const [], ring('999999999999.5'))!;
      expect(tillLinesWithItem(basket, ring('0.5')), isNull);
      expect(basket.single.quantity, '999999999999.5');
      expect(tillLinesWithItem(basket, ring('0.4'))!.single.quantity, '999999999999.9');
    });

    test('a deposit brought back past the largest quantity leaves the basket as it was', () {
      final basket = tillLinesWithReturn(const <TillLine>[], itemId: 'crate', name: 'Crate', unit: 'piece', quantity: '999999999999')!;
      expect(tillLinesWithReturn(basket, itemId: 'crate', name: 'Crate', unit: 'piece', quantity: '1'), isNull);
      expect(basket.single.quantity, '999999999999');
    });
  });
}
