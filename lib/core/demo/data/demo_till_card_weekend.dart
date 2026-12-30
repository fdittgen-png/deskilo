// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A weekend the Demo shop sold by card: 420.00 on Saturday and 310.00 on Sunday, each day closed without a difference. The
// terminal's bank paid both on the Monday less its charge, 725.63, which stands on the Demo's statement. It is the weekend
// before the one of demo_till_saturday.dart, so its Monday is past whatever day the Demo opens on.
import '../demo_names.dart';
import 'demo_stock_registry.dart';
import 'demo_till.dart';
import 'demo_till_saturday.dart' show demoSaturdayBefore;

/// What the bank kept of the weekend's card sales.
const int _chargeMinor = 437;

/// The cash the till opened with, and closed with: nothing was sold for cash.
const int _floatMinor = 15000;

/// The receipts of one day: bags of beans, mugs, litres of oat milk and coffees to go.
typedef _Baskets = List<({int beans, int mugs, int milk, int coffees})>;

const _Baskets _saturday = [
  (beans: 5, mugs: 0, milk: 0, coffees: 2),
  (beans: 4, mugs: 0, milk: 0, coffees: 3),
  (beans: 5, mugs: 0, milk: 0, coffees: 1),
  (beans: 3, mugs: 0, milk: 0, coffees: 4),
];

const _Baskets _sunday = [
  (beans: 3, mugs: 2, milk: 1, coffees: 5),
  (beans: 4, mugs: 1, milk: 0, coffees: 4),
  (beans: 3, mugs: 2, milk: 2, coffees: 7),
];

/// The price of [item] in the Demo's stock.
int _price(String item) => DemoStockRegistry.catalogue[item]!.$2;

/// A coffee to go at the counter, as on the other Saturday.
const int _coffeeMinor = 120;

/// The lines of the receipt [b].
List<DemoSeededLine> _lines(({int beans, int mugs, int milk, int coffees}) b) => [
  for (final (label, count, unit, each, goods) in [
    (DemoNames.of(DemoName.coffeeBeans), b.beans, 'kg', _price('demo-item-beans'), true),
    (DemoNames.of(DemoName.mugs), b.mugs, 'piece', _price('demo-item-mugs'), true),
    (DemoNames.of(DemoName.oatMilk), b.milk, 'l', _price('demo-item-milk'), true),
    ('Coffee', b.coffees, 'unit', _coffeeMinor, false),
  ])
    if (count != 0) (label: label, quantity: '$count', unit: unit, each: each, goods: goods),
];

/// The two days before [now] with their receipts, Saturday first; each from 10:00.
List<(DateTime, _Baskets)> _days(DateTime now) {
  final open = demoSaturdayBefore(now);
  DateTime at(int daysBefore) => DateTime.utc(open.year, open.month, open.day - daysBefore, 10);
  return [(at(7), _saturday), (at(6), _sunday)];
}

/// What the bank paid for the weekend before [now], and on which Monday.
({DateTime day, int minor}) demoCardPayout(DateTime now) {
  final [(saturday, _), _] = _days(now);
  final sold = _days(now)
      .expand((d) => d.$2)
      .expand(_lines)
      .fold(0, (sum, l) => sum + l.each * int.parse(l.quantity));
  return (day: DateTime.utc(saturday.year, saturday.month, saturday.day + 2), minor: sold - _chargeMinor);
}

/// Seeds [till]'s weekend of card sales on its front counter; a till without a drawer or a clock has none.
DemoTill seedDemoCardWeekend(DemoTill till) {
  final drawer = till.drawer;
  final clock = till.clock;
  if (drawer == null || clock == null) return till;
  const front = 'demo-till-front';
  for (final (day, baskets) in _days(clock())) {
    final date = day.toIso8601String().substring(0, 10);
    final session = drawer.seedSession(front, _floatMinor);
    for (final (i, basket) in baskets.indexed) {
      final at = day.add(Duration(hours: i));
      till.seedSale('demo-receipt-cards-$date-${i + 1}', front, at, _lines(basket), card: true);
    }
    drawer.seedClosedDay(session, countedMinor: _floatMinor, businessDate: date);
  }
  return till;
}
