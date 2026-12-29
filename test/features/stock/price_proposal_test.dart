// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one function that works out a proposed price, by a table.
import 'package:deskilo/features/stock/domain/price_proposal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const one = 1, twelve = 12;
  final rows = <(String, {int cost, int pack, int margin, num vat, String? rounding, int major, int? price})>[
    ('half as much again', cost: 400, pack: one, margin: 5000, vat: 0, rounding: '0.10', major: 100, price: 600),
    ('a margin of 0 is the cost', cost: 437, pack: one, margin: 0, vat: 0, rounding: null, major: 100, price: 437),
    ('"none" rounds nothing', cost: 437, pack: one, margin: 0, vat: 0, rounding: 'none', major: 100, price: 437),
    ('to the cent, half up', cost: 333, pack: one, margin: 5000, vat: 0, rounding: 'none', major: 100, price: 500),
    ('up to the next ten cents', cost: 401, pack: one, margin: 5000, vat: 0, rounding: '0.10', major: 100, price: 610),
    ('up to the next five cents', cost: 401, pack: one, margin: 5000, vat: 0, rounding: '0.05', major: 100, price: 605),
    ('a price on the step stays', cost: 605, pack: one, margin: 0, vat: 0, rounding: '0.05', major: 100, price: 605),
    ('up to the next .99', cost: 400, pack: one, margin: 5000, vat: 0, rounding: '0.99', major: 100, price: 699),
    ('a price that ends in .99 stays', cost: 699, pack: one, margin: 0, vat: 0, rounding: '0.99', major: 100, price: 699),
    ('with VAT', cost: 400, pack: one, margin: 5000, vat: 20, rounding: '0.10', major: 100, price: 720),
    ('with VAT of a part of a percent', cost: 1000, pack: one, margin: 0, vat: 5.5, rounding: null, major: 100, price: 1055),
    ('one of a pack: no part of a cent is lost', cost: 1000, pack: twelve, margin: 5000, vat: 20, rounding: null, major: 100, price: 150),
    ('a currency without cents takes no step below one', cost: 401, pack: one, margin: 5000, vat: 0, rounding: '0.10', major: 1, price: 602),
    ('a currency with three decimals', cost: 4001, pack: one, margin: 5000, vat: 0, rounding: '0.10', major: 1000, price: 6100),
    ('a cost of nothing proposes nothing', cost: 0, pack: one, margin: 5000, vat: 0, rounding: '0.99', major: 100, price: null),
    ('a very large cost is still exact', cost: 3000000000000001, pack: one, margin: 10000, vat: 20, rounding: null, major: 100, price: 7200000000000002),
    ('an amount too large to say', cost: 9007199254740991, pack: one, margin: 10000, vat: 20, rounding: null, major: 100, price: null),
  ];
  for (final (name, net, vat, paid) in const <(String, int, num?, int?)>[
    ('with the VAT of the article', 2400, 20, 2880),
    ('rounded to the cent, half up', 1010, 5.5, 1066),
    ('a rate of 0 adds nothing', 2400, 0, 2400),
    ('a rate nobody knows gives no cost', 2400, null, null),
    ('an amount too large to say', 9007199254740991, 20, null),
  ]) {
    test('what a business pays that gets no VAT back: $name', () {
      final cost = costWithVat((minor: net, num: twelve, den: one), vat);
      expect(cost, paid == null ? null : (minor: paid, num: twelve, den: one));
    });
  }
  for (final (name, :cost, :pack, :margin, :vat, :rounding, :major, :price) in rows) {
    test(name, () {
      expect(proposedPriceMinor(cost: (minor: cost, num: pack, den: 1), marginBps: margin, vatPercent: vat, rounding: rounding, minorPerMajor: major), price);
    });
  }
}
