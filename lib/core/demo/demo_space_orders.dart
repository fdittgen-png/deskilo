// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the sales orders, one store per Demo space, built when first
// read and kept for the session. Atelier du Marché (the reference space) took a
// telephone order from Atelier Lumi on Monday, confirmed as ORD-2026-0001, and
// holds the draft of another for Hanna Weiss; every other space starts with
// none. The orders are synthetic and belong to the Demo alone.
// #4623 SO2 -- each space's orders and quotes know each other: an order is made
// from an accepted quote, and the quote names its order. Atelier Lumi's quote
// for twenty aprons, accepted last week, became the order confirmed that day.
// #4623 SO5 -- the Demo delivers from orders too: the telephone order's six
// mugs leave the store on the Thursday of its week (seedDemoOrderDelivery).
import '../../features/money/domain/customer_order.dart';
import '../time/calendar_days.dart';
import 'data/demo_money.dart';
import 'data/fake_customer_orders.dart';
import 'data/money/demo_goods_delivery.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';
import 'seed/demo_customer_quote_seed.dart' show demoQuoteWithOrder;

final _made = Expando<Map<DemoSpaceKey, FakeCustomerOrderRepository>>('demo sales orders');

/// The sales orders of [key]'s space in [fixture]'s session, linked with the space's quotes.
FakeCustomerOrderRepository demoCustomerOrders(DemoFixture fixture, DemoSpaceKey key) =>
    (_made[fixture] ??= {}).putIfAbsent(key, () {
      final now = fixture.seededAt;
      final quotes = fixture.stores.at(key).customerQuotes;
      final orders = FakeCustomerOrderRepository(clock: () => now)
        ..quoteOf = quotes.forOrder
        ..quoteInvoiced = quotes.convertedByOrder;
      quotes.orderOf = orders.orderOfQuote;
      if (key != DemoSpaceKey.home) return orders;
      final today = DateTime(now.year, now.month, now.day);
      // Monday of this week: the day the telephone order came in.
      orders.seedTelephoneOrders(key.id, monday: _mondayOf(now), today: today);
      return orders
        ..seedConfirmedFromQuote(key.id, quotes.seededId(key.id, demoQuoteWithOrder), on: addCalendarDays(today, -7));
    });

/// The Monday of [now]'s week, the day the telephone order came in.
DateTime _mondayOf(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return addCalendarDays(today, 1 - today.weekday);
}

/// #4623 SO5 -- the deliveries of [key]'s space deliver from its orders; in the reference space the telephone order's
/// goods leave the store on the Thursday of its week (today, when Thursday is still to come).
Future<void> seedDemoOrderDelivery(DemoFixture fixture, DemoSpaceKey key, DemoMoney money, DemoInvoiceGoods goods) async {
  final orders = demoCustomerOrders(fixture, key);
  final port = demoGoodsDeliveryOf(money, () => goods, money.clock)..orderLines = orders.linesInForce;
  if (key != DemoSpaceKey.home) return;
  final now = fixture.seededAt;
  final thursday = addCalendarDays(_mondayOf(now), 3);
  final telephone = (await orders.orders(key.id)).where(
    (o) => o.status == OrderStatus.confirmed && o.originQuoteId == null && goodsOfOrder(o).isNotEmpty,
  );
  for (final order in telephone) {
    await port.deliverOrderGoods(key.id, order.id, requestId: 'demo-seed-order-delivery-${order.id}',
        at: thursday.isAfter(now) ? now : thursday);
  }
}

/// The goods lines of [order]'s revision in force.
List<StandaloneLine> goodsOfOrder(CustomerOrder order) =>
    (order.current?.lines ?? const <StandaloneLine>[]).where((l) => l.supply == 'goods').toList();
