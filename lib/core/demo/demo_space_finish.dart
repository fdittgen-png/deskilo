// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business of the Demo did before the visitor came, beyond its rows: the deposits it asked and was paid, the
// goods it credited, delivered and lent out, the service it was ordered, the appointments its clients took, the count
// of its shelf that was due. These run through the same commands as a visitor's own, and they draw invoice numbers and
// match payments; so they run once, in this order, before the business is handed to its first reader. Reading a page
// therefore adds nothing: every figure stands from the start, whichever page is opened first.
import 'data/demo_sessions.dart' show demoAppointmentsOf;
import 'demo_fixture.dart';
import 'demo_space_fulfilments.dart' show demoServiceFulfilments;
import 'demo_space_orders.dart' show demoCustomerOrders;
import 'demo_spaces.dart';
import 'routing/demo_space_stock_kit.dart' show DemoStocks;
import 'routing/demo_space_till_ports.dart' show DemoTills;
import 'seed/demo_commerce_seed.dart' show renewDemoVatDeclarations;
import 'seed/demo_customer_quote_seed.dart' show demoQuoteWithOrder;
import 'seed/demo_freelancer_seed.dart' show seedFreelancerEngagement;
import 'seed/demo_order_deposit_seed.dart';
import 'seed/demo_practice_sessions_seed.dart' show demoPracticeAppointments;
import 'seed/demo_quote_deposit_seed.dart';
import 'seed/demo_session_facts.dart' show demoBrightonStartsWith;

/// Brings the business [key] of [fixture] to where its story stands when the Demo opens.
Future<void> finishDemoSpace(DemoFixture fixture, DemoSpaceKey key) async {
  final money = fixture.space(key).money;
  // the numbers its sales orders took are drawn
  final orders = demoCustomerOrders(fixture, key);
  // its return, its books and its figures read the till beside the money, whether or not the till was opened
  DemoTills.on(fixture).join(key, money);
  switch (key) {
    case DemoSpaceKey.home:
      final quotes = fixture.stores.at(key).customerQuotes;
      await payDemoQuoteDeposit(quotes, money, key.id, fixture.seededAt);
      await payDemoOrderDeposit(
        orders,
        key.id,
        quotes.seededId(key.id, demoQuoteWithOrder),
        fixture.seededAt,
      );
      await DemoStocks.on(fixture).at(key).seed(fixture, key);
      // last: a deposit that came in some days ago can lie in the quarter that is prepared
      renewDemoVatDeclarations(money, fixture.seededAt);
    case DemoSpaceKey.shop:
      await DemoStocks.on(fixture).at(key).seed(fixture, key);
    case DemoSpaceKey.freelancer:
      await seedFreelancerEngagement(
        demoServiceFulfilments(fixture, key),
        fixture.stores.at(key).customerQuotes,
      );
    case DemoSpaceKey.studio:
      await demoAppointmentsOf(money)
          .bookBefore(key.id, demoBrightonStartsWith(fixture.seededAt));
    case DemoSpaceKey.practice:
      await demoAppointmentsOf(money)
          .bookBefore(key.id, demoPracticeAppointments(fixture.seededAt));
    case _:
  }
}
