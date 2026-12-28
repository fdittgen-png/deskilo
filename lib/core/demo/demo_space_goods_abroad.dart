// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one place that connects what a Demo space says of goods that cross a border with the customers, the profiles, the
// quotes and the orders it reads.
import 'data/fake_customer_orders.dart';
import 'data/fake_customer_quotes.dart';
import 'data/money/standalone/demo_goods_abroad.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';

/// What the space [key] of [fixture] says of goods abroad.
DemoGoodsAbroad demoGoodsAbroadOf(DemoFixture fixture, DemoSpaceKey key) =>
    fixture.space(key).money.standaloneInvoiceCommands.abroad;

/// Has [abroad] read the customers of the space [key] of [fixture] and the profiles of its people. It is wired with the space
/// itself, so an invoice is asked about its goods whatever page was opened before.
void demoGoodsAbroadReads(DemoFixture fixture, DemoSpaceKey key, DemoGoodsAbroad abroad) => abroad
  ..customers ??= (() => fixture.stores.at(key).billingCustomers)
  ..profiles ??= (() => fixture.profiles);

/// Has the [quotes] and [orders] of the space [key] ask about their goods, and an invoice ask about the document it is made
/// from.
void askAboutGoodsAbroad(
  DemoFixture fixture,
  DemoSpaceKey key,
  FakeCustomerQuoteRepository quotes,
  FakeCustomerOrderRepository orders,
) {
  final abroad = demoGoodsAbroadOf(fixture, key)
    ..quoteOf = quotes.goodsById
    ..orderOf = orders.goodsById;
  quotes.abroad = abroad;
  orders.abroad = abroad;
}
