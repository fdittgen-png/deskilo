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
import '../time/calendar_days.dart';
import 'data/fake_customer_orders.dart';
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
      orders.seedTelephoneOrders(key.id, monday: addCalendarDays(today, 1 - today.weekday), today: today);
      return orders
        ..seedConfirmedFromQuote(key.id, quotes.seededId(key.id, demoQuoteWithOrder), on: addCalendarDays(today, -7));
    });
