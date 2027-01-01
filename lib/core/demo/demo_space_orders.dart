// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the sales orders, one store per Demo space, built when first
// read and kept for the session. Atelier du Marché (the reference space) took a
// telephone order from Atelier Lumi on Monday, confirmed as ORD-2026-0001, and
// holds two drafts, one with the freight its goods bear and one for Hanna
// Weiss; Kessler Conseil took the order of its project; every other space starts with none. The orders are synthetic and
// belong to the Demo alone.
// #4623 SO2 -- each space's orders and quotes know each other: an order is made
// from an accepted quote, and the quote names its order. Atelier Lumi's quote
// for twenty aprons, accepted last week, became the order confirmed that day.
// #4623 SO5 -- the Demo delivers from orders too: four of the telephone
// order's six mugs leave the store on the Thursday of its week, two are left
// to deliver (seedDemoOrderDelivery).
// Atelier Lumi ordered more coffee today than the store has and expects: that order says what it still needs.
// Nordlicht GmbH in Germany bought mugs: delivered and invoiced without VAT (seed/demo_goods_abroad_seed.dart).
import '../../features/money/providers/charge_code_providers.dart' show InMemoryChargeCodes;
import '../time/calendar_days.dart';
import 'data/demo_customer_item_codes.dart' show DemoCustomerCodeStore;
import 'data/demo_document_charges.dart' show demoChargeLine;
import 'data/demo_document_handover.dart' show DemoDocumentHandover;
import 'data/demo_money.dart';
import 'data/demo_orders_domain.dart' show HandoverAddress, SalesPolicyScope;
import 'data/demo_stock_ledger.dart' show DemoPromisedLine;
import 'data/fake_customer_order_story.dart' show DemoOrderActor;
import 'data/fake_customer_orders.dart';
import 'data/money/demo_goods_delivery.dart';
import 'data/quotes/demo_quotes_domain.dart' show StandaloneLine;
import 'dataset/demo_cast.dart';
import 'demo_fixture.dart';
import 'demo_names.dart';
import 'demo_space_goods_abroad.dart' show askAboutGoodsAbroad;
import 'demo_space_quote_keepers.dart';
import 'demo_spaces.dart';
import 'seed/demo_customer_code_seed.dart';
import 'seed/demo_customer_quote_seed.dart' show demoQuoteWithOrder;
import 'seed/demo_freelancer_seed.dart' show seedFreelancerOrder;
import 'seed/demo_goods_abroad_seed.dart' show seedDemoGoodsAbroadOrder;
import 'seed/demo_shared_order_seed.dart' show seedDemoSharedDelivery;

final _made = Expando<Map<DemoSpaceKey, FakeCustomerOrderRepository>>('demo sales orders');

final _codes = Expando<Map<DemoSpaceKey, DemoCustomerCodeStore>>('demo customers own codes');

/// The codes the customers of [key]'s space have for its goods: its orders name them, its cards change them.
DemoCustomerCodeStore demoCustomerCodes(DemoFixture fixture, DemoSpaceKey key) => (_codes[fixture] ??= {}).putIfAbsent(
  key,
  () => DemoCustomerCodeStore(key == DemoSpaceKey.home ? seedDemoCustomerCodes() : const []),
);

/// The stores made so far in [fixture]. The space of [key] is whole first: it lays down its orders itself, once, whoever
/// asks for them before the space.
Map<DemoSpaceKey, FakeCustomerOrderRepository> _madeWith(DemoFixture fixture, DemoSpaceKey key) {
  fixture.space(key);
  return _made[fixture] ??= {};
}

/// The sales orders of [key]'s space in [fixture]'s session, linked with the space's quotes.
FakeCustomerOrderRepository demoCustomerOrders(DemoFixture fixture, DemoSpaceKey key) =>
    _madeWith(fixture, key).putIfAbsent(key, () {
      final now = fixture.seededAt;
      final quotes = fixture.stores.at(key).customerQuotes;
      final money = fixture.space(key).money;
      // #4996 -- numbered from the space's own order series, as its series page previews it
      final orders = FakeCustomerOrderRepository(clock: () => now, drawNumber: (j) => demoDrawNumber(money, j))
        // #4880 -- invoiced through the space's own money, from its one invoice series
        ..invoicing = fixture.space(key).money.standaloneInvoiceCommands
        ..quoteOf = quotes.forOrder
        ..customerCodes = demoCustomerCodes(fixture, key).ofLines
        ..actor = (() => _actorOf(fixture))
        ..quoteInvoiced = quotes.convertedByOrder
        // with deliveries switched off, an invoice takes the goods out itself
        ..goodsLeaveWithInvoice = (() => !money.standaloneInvoiceCommands.goodsOnDelivery())
        // a customer met once is made, edited and let go among the space's own customers
        ..oneTimeCustomers = fixture.stores.at(key).billingCustomers
        // a new order takes its customer's usual method, as the space's customers keep it
        ..usualMethodOf = ((workspaceId, subjectId) => fixture.stores
            .at(key)
            .billingCustomers
            .of(workspaceId)
            .where((c) => c.subjectId == subjectId)
            .firstOrNull // empty-ok: a customer the space does not keep has no usual method
            ?.paymentMethod
            ?.wireName)
        // what a customer, its group and the space say of partial deliveries, as the space's customers keep it
        ..partialDeliveryOf = ((workspaceId, subjectId) => fixture.stores
            .at(key)
            .billingCustomers
            .policies
            .holds(workspaceId, SalesPolicyScope.customer, subjectId));
      quotes
        ..orderOf = orders.orderOfQuote
        ..inForceOfQuote = orders.inForceOfQuote
        ..keptElsewhere = (_, quoteId) => demoQuoteKeptElsewhere(fixture, key, quoteId);
      orders.depositOf = quotes.depositOf;
      // how the goods of the space's quotes and orders change hands, and the addresses its customers have
      final customers = fixture.stores.at(key).billingCustomers;
      final handover = DemoDocumentHandover(
        goodsDelivered: () => money.standaloneInvoiceCommands.goodsOnDelivery(),
        businessMode: () => customers.handoverMode(),
        addressesOf: customers.documentAddresses,
        vatIdsOf: customers.vatNumbers.all,
      );
      quotes.handover = handover;
      orders.handoverOfQuote = quotes.handoverOf;
      askAboutGoodsAbroad(fixture, key, quotes, orders);
      if (key == DemoSpaceKey.freelancer) {
        seedFreelancerOrder(orders, now);
        // it keeps no stock, so its deliveries take from none
        final port = demoGoodsDeliveryOf(money, () => null, money.clock);
        _deliverOrders(fixture, key, orders, port);
        seedDemoSharedDelivery(orders, port, now);
      }
      if (key != DemoSpaceKey.home) return orders..handover = handover;
      final today = DateTime(now.year, now.month, now.day);
      // Monday of this week: the day the telephone order came in.
      _seedTelephoneOrders(orders, key.id, handover, monday: _mondayOf(now), today: today);
      final accepted = quotes.seededId(key.id, demoQuoteWithOrder);
      orders
        ..seedConfirmedFromQuote(key.id, accepted, on: addCalendarDays(today, -7))
        ..seedConfirmed(
          key.id,
          subjectId: 'demo-customer-lumi',
          lines: [_beansOrdered],
          orderedOn: today,
          extras: (requestedOn: addCalendarDays(today, 2), buyerReference: '', notes: ''),
        );
      seedDemoGoodsAbroadOrder(orders, handover, now);
      // last: a seeded order must not ask the space's settings, which a screen closed by now may have read
      return orders..handover = handover;
    });

/// The goods [key]'s space still owes its customers: what is left to deliver of each goods line of its confirmed and
/// invoiced orders, returns aside. With deliveries switched off the invoice took the goods out, so it leaves none.
List<DemoPromisedLine> demoPromisedGoods(
  DemoFixture fixture,
  DemoSpaceKey key,
  DemoMoney money,
  DemoInvoiceGoods goods,
) {
  final orders = demoCustomerOrders(fixture, key);
  final port = demoGoodsDeliveryOf(money, () => goods, money.clock);
  return [
    for (final o in orders.owing(key.id))
      ...port.leftOf(o.id, orders.linesInForce(key.id, o.id), invoiceId: o.invoice?.id),
  ];
}

/// The person the Demo is looked at as, whom a cancellation names; null for a persona that is no person of the cast.
DemoOrderActor? _actorOf(DemoFixture fixture) {
  for (final person in demoCast) {
    if (person.memberId == fixture.actor.memberId) return (memberId: person.memberId, name: person.name);
  }
  return null;
}

/// The Monday of [now]'s week, the day the telephone order came in.
DateTime _mondayOf(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return addCalendarDays(today, 1 - today.weekday);
}

/// Lets [port], the deliveries of [key]'s space, deliver from its [orders]; the orders say what left, and a linked customer
/// hears of it.
void _deliverOrders(
  DemoFixture fixture,
  DemoSpaceKey key,
  FakeCustomerOrderRepository orders,
  DemoGoodsDelivery port,
) {
  port
    ..orderLines = orders.linesInForce
    ..orderSince = orders.confirmedSince
    ..orderCustomer = orders.customerOf
    ..customerCode = ((customerId, line) => demoCustomerCodes(fixture, key)
        .forLine(customerId, itemId: line.itemId, variantId: line.variantId, unit: line.unit))
    ..orderDelivery = orders.deliveryOf
    ..destinations = orders.destinationsOf
    ..buyerTold = ((orderId, lineId) => orders.buyerTold?.call(orderId, lineId))
    ..orderStands = ((orderId) => orders.standing(key.id, orderId))
    ..onDelivered = orders.noteDelivered
    ..onTracked = orders.noteTracked
    ..onShipped = () async => orders.onShipped?.call(key.id);
  orders
    ..deliveredOf = port.takenOf
    ..creditedAhead = port.creditedAhead;
}

/// #4623 SO5 -- the deliveries of [key]'s space deliver from its orders; in the reference space a part of the
/// telephone order's mugs leaves the store on the Thursday of its week (today, when Thursday is still to come); the rest
/// is left to deliver.
Future<void> seedDemoOrderDelivery(
  DemoFixture fixture,
  DemoSpaceKey key,
  DemoMoney money,
  DemoInvoiceGoods goods,
) async {
  final orders = demoCustomerOrders(fixture, key);
  final port = demoGoodsDeliveryOf(money, () => goods, money.clock);
  _deliverOrders(fixture, key, orders, port);
  if (key != DemoSpaceKey.home) return;
  final now = fixture.seededAt;
  final thursday = addCalendarDays(_mondayOf(now), 3);
  // the rows themselves: this runs before the business is handed to a reader
  for (final order in orders.owing(key.id).toList()) {
    // the telephone order: confirmed, taken without a quote, with goods
    if (order.status.name != 'confirmed' || order.quoteId != null) continue;
    // not the order of coffee, which waits for its goods
    final lines = orders.linesInForce(key.id, order.id);
    if (!lines.any((l) => l.itemId == 'demo-item-mugs')) continue;
    await port.deliverOrderGoods(key.id, order.id,
        quantities: {DemoNames.of(DemoName.mugs): _mugsDelivered},
        requestId: 'demo-seed-order-delivery-${order.id}', at: thursday.isAfter(now) ? now : thursday);
  }
}

/// More coffee than the store has and expects together, wanted a day before its supplier can bring the rest: the order
/// that shows what is still needed.
StandaloneLine get _beansOrdered => StandaloneLine(description: DemoNames.of(DemoName.coffeeBeans), quantity: '40',
    unitCode: 'kg', unitLabel: 'kg', unEceCode: 'KGM', unitPrice: '28', supply: 'goods', itemId: 'demo-item-beans');

/// Mugs worth less than the amount from which the freight is free.
StandaloneLine get _mugsToDeliver => StandaloneLine(description: DemoNames.of(DemoName.mugs), quantity: '12',
    unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50', supply: 'goods', itemId: 'demo-item-mugs');

/// How many of the telephone order's mugs left the store.
const _mugsDelivered = '4';

/// Atelier du Marché's orders: a telephone order from Atelier Lumi taken on
/// [monday], confirmed, wanted three days later and promised to ship the day
/// before -- aprons, and six mugs from the store: five to Atelier Lumi's
/// warehouse (four of them delivered on the Thursday) and one to its own address; and the draft of more
/// mugs to deliver, with the freight they bear, and the one of Hanna Weiss, both taken [today].
void _seedTelephoneOrders(
FakeCustomerOrderRepository orders,
String workspaceId,
DemoDocumentHandover rules, {
required DateTime monday,
required DateTime today,
}) {
  const aprons = StandaloneLine(description: 'Linen apron', quantity: '12', unitCode: 'piece', unitLabel: 'pc',
      unEceCode: 'C62', unitPrice: '24');
  const workshop = StandaloneLine(
    description: 'Workshop day',
    quantity: '1',
    unitCode: 'day',
    unitLabel: 'd',
    unEceCode: 'DAY',
    unitPrice: '650',
  );
  final mugs = StandaloneLine(description: DemoNames.of(DemoName.mugs), quantity: '5', unitCode: 'piece',
      unitLabel: 'pc',
      unEceCode: 'C62', unitPrice: '9.50', supply: 'goods', itemId: 'demo-item-mugs');
  // this one goes to the customer's own address, beside the warehouse the rest of the order goes to
  final sample = mugs
      .copyWith(description: 'Mug for the front desk', quantity: '1')
      .withDeliveryAddress(const HandoverAddress());
  orders
    ..seedConfirmed(
      workspaceId,
      subjectId: 'demo-customer-lumi',
      lines: [aprons, mugs, sample],
      orderedOn: monday,
      extras: (
        requestedOn: addCalendarDays(monday, 3),
        buyerReference: 'By telephone',
        notes: 'Ring at the gate.',
      ),
    )
    // its goods go to the customer's warehouse, not to the address it is billed at
    ..seedDeliveredLast(workspaceId, rules)
    // the seller promised to ship it the day before it is wanted
    ..seedShipDayLast(workspaceId, addCalendarDays(monday, 2))
    // the order that shows a delivery charge: a draft of goods to deliver, with the freight a save adds by itself
    ..seedDraft(workspaceId, subjectId: 'demo-customer-lumi', lines: [_mugsToDeliver], orderedOn: today)
    ..seedChargedLast(
      workspaceId,
      rules,
      demoChargeLine(
        InMemoryChargeCodes.starter().codes.firstWhere((code) => code.auto),
        currency: orders.currency,
        group: 'demo-freight',
      ),
    )
    ..seedDraft(workspaceId, subjectId: 'demo-customer-weiss', lines: const [workshop], orderedOn: today)
    ..seedConfirmed(workspaceId, subjectId: 'demo-customer-lumi', lines: const [workshop], orderedOn: monday)
    ..seedCancelLast(workspaceId, 'Customer cancelled before delivery');
}
