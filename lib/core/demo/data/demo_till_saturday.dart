// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- the Demo shop's Saturday on the front counter, closed with its day: the till opened with 150.00, twenty
// cash sales (875.25), 12.40 of oat milk paid out of the drawer for its bill ([kDemoSaturdayMilkBill], seeded in
// demo_purchase_history_seed.dart), counted 1 012.35 against the 1 012.85 expected (-0.50, a coin dropped), and the
// day's report. The day is the Saturday of the week before the Demo's day, so it is past whatever day the Demo
// opens on.
import 'demo_stock_registry.dart';
import 'demo_till.dart';

/// The Saturday the Demo's front counter was worked and closed: the one of the week before [now]'s day (the receipts
/// from 9:00, one every half hour).
DateTime demoSaturdayBefore(DateTime now) {
  final day = DateTime.utc(now.year, now.month, now.day);
  final back = (day.weekday - DateTime.saturday) % 7;
  return day
      .subtract(Duration(days: back == 0 ? 7 : back))
      .add(const Duration(hours: 9));
}

/// The bill of the oat milk paid out of the drawer that Saturday.
const String kDemoSaturdayMilkBill = 'demo-bill-milk-saturday';

/// A coffee to go, sold at the counter as a service.
const int _coffeeToGoMinor = 235;

/// Seeds [till]'s closed Saturday on its front counter; a till without a drawer or a clock has none.
DemoTill seedDemoSaturday(DemoTill till) {
  final drawer = till.drawer;
  final clock = till.clock;
  if (drawer == null || clock == null) return till;
  final saturday = demoSaturdayBefore(clock());
  const front = 'demo-till-front';
  final session = drawer.seedSession(front, 15000);
  int price(String item) => DemoStockRegistry.catalogue[item]!.$2;
  for (final (i, basket) in _baskets.indexed) {
    final id = 'demo-receipt-saturday-${i + 1}';
    final lines =
        <({String label, int count, String unit, int each, bool goods})>[];
    void add(
      String label,
      int count,
      String unit,
      int each, {
      bool goods = true,
    }) {
      if (count == 0) return;
      lines.add((
        label: label,
        count: count,
        unit: unit,
        each: each,
        goods: goods,
      ));
    }

    add('Coffee beans', basket.beans, 'kg', price('demo-item-beans'));
    add('Oat milk', basket.milk, 'l', price('demo-item-milk'));
    add('Mug', basket.mugs, 'unit', price('demo-item-mugs'));
    add('Coffee to go', basket.coffees, 'unit', _coffeeToGoMinor, goods: false);
    till.seedCashSale(
      id,
      front,
      saturday.add(Duration(minutes: 30 * i)),
      lines,
    );
  }
  drawer.seedClosedDay(
    session,
    paidOut: (minor: 1240, purchaseId: kDemoSaturdayMilkBill),
    countedMinor: 101235,
    reason: (code: 'coin_dropped', name: 'Coin dropped'),
    businessDate: saturday.toIso8601String().substring(0, 10),
  );
  return till;
}

/// The Saturday's twenty cash sales: bags of beans, litres of oat milk, mugs and coffees to go; 875.25 in all.
const List<({int beans, int milk, int mugs, int coffees})> _baskets = [
  (beans: 2, milk: 1, mugs: 0, coffees: 2),
  (beans: 1, milk: 1, mugs: 0, coffees: 1),
  (beans: 2, milk: 2, mugs: 0, coffees: 1),
  (beans: 1, milk: 3, mugs: 1, coffees: 2),
  (beans: 2, milk: 0, mugs: 0, coffees: 1),
  (beans: 1, milk: 1, mugs: 0, coffees: 1),
  (beans: 2, milk: 2, mugs: 0, coffees: 2),
  (beans: 1, milk: 3, mugs: 0, coffees: 1),
  (beans: 2, milk: 0, mugs: 0, coffees: 1),
  (beans: 1, milk: 1, mugs: 0, coffees: 2),
  (beans: 2, milk: 2, mugs: 1, coffees: 1),
  (beans: 1, milk: 3, mugs: 0, coffees: 1),
  (beans: 2, milk: 0, mugs: 0, coffees: 2),
  (beans: 1, milk: 1, mugs: 0, coffees: 1),
  (beans: 2, milk: 2, mugs: 0, coffees: 1),
  (beans: 1, milk: 3, mugs: 0, coffees: 2),
  (beans: 2, milk: 0, mugs: 0, coffees: 1),
  (beans: 1, milk: 1, mugs: 1, coffees: 1),
  (beans: 2, milk: 2, mugs: 0, coffees: 2),
  (beans: 1, milk: 3, mugs: 0, coffees: 1),
];
