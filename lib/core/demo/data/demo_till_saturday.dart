// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- the Demo shop's Saturday on the front counter, closed with its day: the till opened with 150.00, twenty
// sales (852.39: 815.04 in cash, 37.35 by card), 12.40 of oat milk paid out of the drawer for its bill
// ([kDemoSaturdayMilkBill], seeded in demo_purchase_history_seed.dart), counted 952.14 against the 952.64 expected
// (-0.50, a coin dropped), and the day's report. #4576 -- the morning carries the till's other cases: two baskets with
// beans weighed at the scale, a discount above the limit a supervisor approved and one refused (that basket sold at its
// price), and a card whose answer was lost and read back from the terminal's journal. The day is the Saturday of the week before the Demo's day, so it is past whatever day the Demo
// opens on.
import '../../../features/money/domain/till_quantity.dart';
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

/// #4576 -- the supervisor asked for the discounts above the limit, and the percent asked.
const String kDemoSaturdaySupervisor = 'demo-member';
const String _discountPercent = '20';

/// #4576 -- what a basket carries beside its goods, by its number in the morning.
enum _Twist { weighedSmall, weighedLarge, approved, refused, card }

const Map<int, _Twist> _twists = {4: _Twist.weighedSmall, 8: _Twist.approved, 12: _Twist.weighedLarge, 16: _Twist.refused, 18: _Twist.card};

/// The weight of beans a weighed basket took from the scale.
String? _weighed(_Twist? twist) => switch (twist) {
  _Twist.weighedSmall => '0.35',
  _Twist.weighedLarge => '0.75',
  _ => null,
};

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
    final twist = _twists[i + 1];
    final lines = <({String label, String quantity, String unit, int gross, bool goods})>[];
    void add(String label, int count, String unit, int each, {bool goods = true}) {
      if (count > 0) lines.add((label: label, quantity: '$count', unit: unit, gross: count * each, goods: goods));
    }

    final weighed = _weighed(twist);
    if (weighed != null) {
      // weighed at the scale: the exact weight, at the price of a kilogram (tillLineAmount)
      lines.add((label: 'Coffee beans', quantity: weighed, unit: 'kg', gross: tillLineAmount(price('demo-item-beans'), weighed)!, goods: true));
    } else {
      add('Coffee beans', basket.beans, 'kg', price('demo-item-beans'));
    }
    if (twist == _Twist.approved || twist == _Twist.refused) {
      till.seedApproval(receiptId: id, itemId: 'demo-item-milk', percent: _discountPercent, approverMemberId: kDemoSaturdaySupervisor, given: twist == _Twist.approved);
    }
    // the approved discount is taken off each litre, as the server prices it; a refused one leaves the price
    final milk = price('demo-item-milk');
    add('Oat milk', basket.milk, 'l', twist == _Twist.approved ? (milk * (100 - int.parse(_discountPercent)) / 100).round() : milk);
    add('Mug', basket.mugs, 'unit', price('demo-item-mugs'));
    add('Coffee to go', basket.coffees, 'unit', _coffeeToGoMinor, goods: false);
    till.seedSale(id, front, saturday.add(Duration(minutes: 30 * i)), lines, card: twist == _Twist.card);
  }
  drawer.seedClosedDay(
    session,
    paidOut: (minor: 1240, purchaseId: kDemoSaturdayMilkBill),
    countedMinor: 95214,
    reason: (code: 'coin_dropped', name: 'Coin dropped'),
    businessDate: saturday.toIso8601String().substring(0, 10),
  );
  return till;
}

/// The Saturday's twenty baskets: bags of beans, litres of oat milk, mugs and coffees to go (before [_twists]).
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
