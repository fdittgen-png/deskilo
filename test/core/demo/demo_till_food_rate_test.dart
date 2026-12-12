// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4819 -- the Demo's food is not taxed at the standard rate: the rate belongs
// to the product, so coffee beans, oat milk and syrup take their country's
// reduced rate for food, and a mug keeps the standard one. A receipt's tax is
// split by the rates its lines were sold at.
import 'package:deskilo/core/demo/data/demo_till_parts.dart';
import 'package:deskilo/core/demo/data/till/demo_till_rules.dart';
import 'package:deskilo/features/money/domain/till_line.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'food takes the reduced rate of its country, anything else the till rate',
    () {
      expect(demoTillRateFor('demo-item-beans', 'FR', 20), 5.5);
      expect(demoTillRateFor('demo-item-milk', 'DE', 19), 7);
      expect(demoTillRateFor('demo-item-syrup', 'IT', 22), 10);
      expect(demoTillRateFor('demo-item-beans', 'GB', 20), 0);
      expect(
        demoTillRateFor('demo-item-mugs', 'FR', 20),
        20,
        reason: 'a mug is not food',
      );
      expect(
        demoTillRateFor('demo-item-beans', 'XX', 20),
        20,
        reason: 'a country without a known food rate keeps the till rate',
      );
    },
  );

  test('the tax inside a food price at 5.5 % is the reduced one', () {
    // 24,00 EUR of coffee beans: 1,25 EUR of tax at 5.5 %, never 4,00 EUR at 20 %.
    expect(demoTillTax(2400, 5.5), 125);
    expect(demoTillTax(2400, 20), 400);
  });

  test('a receipt of food and a mug is split by rate, the highest first', () {
    Map<String, Object?> line(String name, int gross, num rate) =>
        demoTillFrozenLine(
          TillLine(itemId: '', name: name, quantity: '1', unit: 'unit'),
          gross,
          demoTillTax(gross, rate),
          vatPercent: rate,
          currency: 'EUR',
        );
    final rates = demoTillRatesOf([
      line('Coffee beans', 2400, 5.5),
      line('Mugs', 890, 20),
      line('Oat milk', 210, 5.5),
    ]);
    expect(rates.keys, [20, 5.5]);
    expect(rates[5.5], (
      gross: 2610,
      tax: demoTillTax(2400, 5.5) + demoTillTax(210, 5.5),
    ));
    expect(rates[20], (gross: 890, tax: demoTillTax(890, 20)));
  });
}
