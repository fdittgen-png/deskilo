// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The step a quote and an order offer first, and where an order stands: worked out from what the server says alone.
import 'package:deskilo/features/money/domain/all_at_once.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/order_next_step.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

final _day = DateTime(2026, 10, 5);

/// A line of [quantity] [unit], supplied as goods unless [supply] says otherwise.
StandaloneLine _line(String id, {String quantity = '20', String unit = 'C62', String supply = 'goods'}) => StandaloneLine(
  lineId: id,
  description: 'Line $id',
  quantity: quantity,
  unitCode: unit,
  unitLabel: unit,
  unitPrice: '10',
  supply: supply,
);

final _goods = _line('g');
final _service = _line('s', quantity: '2', unit: 'DAY', supply: 'general');
const _totals = QuoteTotals(totalCents: 28800, currency: 'EUR');

QuoteRevision _offer(int revision, List<StandaloneLine> lines, {bool sent = true, List<String> missing = const []}) =>
    QuoteRevision(
      revision: revision,
      sent: sent,
      draftVersion: 1,
      issuedOn: _day,
      validUntil: _day,
      buyerReference: '',
      purchaseOrder: '',
      notes: '',
      lines: lines,
      totals: sent ? _totals : null,
      contentDigest: '',
      superseded: false,
      missing: missing,
    );

/// A quote in [status] with [revisions].
CustomerQuote _quote(QuoteStatus status, List<QuoteRevision> revisions, {String? invoiceId, QuoteOrder? order}) =>
    CustomerQuote(
      id: 'q',
      subjectId: 'c',
      reference: 'QUO-1',
      status: status,
      expired: false,
      revisions: revisions,
      decision: null,
      invoiceId: invoiceId,
      order: order,
    );

OrderRevision _ordered(int revision, List<StandaloneLine> lines, {bool confirmed = true}) => OrderRevision(
  revision: revision,
  confirmed: confirmed,
  draftVersion: 1,
  orderedOn: _day,
  requestedOn: null,
  buyerReference: '',
  notes: '',
  lines: lines,
  totals: confirmed ? _totals : null,
  superseded: false,
);

/// What left of each of [lines], in the order's own words of the server.
OrderDelivery _left(Map<String, (String, String)> lines, {OrderDeliveryState state = OrderDeliveryState.partial}) =>
    OrderDelivery(
      state: state,
      lines: [
        for (final MapEntry(:key, value: (ordered, delivered)) in lines.entries)
          OrderDeliveryLine(
            lineId: key,
            ordered: ExactQuantity.parse(ordered),
            delivered: ExactQuantity.parse(delivered),
            left: ExactQuantity.parse(ordered) - ExactQuantity.parse(delivered),
          ),
      ],
    );

/// A confirmed order of [lines]; [delivery] null is one that delivers no goods.
CustomerOrder _order({
  OrderStatus status = OrderStatus.confirmed,
  List<StandaloneLine>? lines,
  OrderDelivery? delivery,
  OrderType type = OrderType.sales,
  bool invoiced = false,
  OrderPayment payment = OrderPayment.none,
  List<OrderRevision>? revisions,
}) => CustomerOrder(
  id: 'o',
  subjectId: 'c',
  reference: 'ORD-1',
  status: invoiced ? OrderStatus.invoiced : status,
  revisions: revisions ?? [_ordered(1, lines ?? [_goods])],
  type: type,
  delivery: delivery,
  invoice: invoiced ? (id: 'i', number: 'INV-0098') : null,
  payment: payment,
);

void main() {
  group('the steps of a quote, the one that comes next first', () {
    List<SalesStep> steps(CustomerQuote quote, {bool orders = true}) => quoteSteps(quote, ordersOn: orders);

    test('an accepted quote with goods becomes an order, a service is invoiced, and the other step stays', () {
      CustomerQuote accepted(List<StandaloneLine> lines) => _quote(QuoteStatus.accepted, [_offer(1, lines)]);
      expect(steps(accepted([_goods])), [SalesStep.createOrder, SalesStep.invoice]);
      expect(steps(accepted([_service, _goods])), [SalesStep.createOrder, SalesStep.invoice], reason: 'goods among them');
      expect(steps(accepted([_service])), [SalesStep.invoice, SalesStep.createOrder]);
      expect(steps(accepted([_goods]), orders: false), [SalesStep.invoice], reason: 'orders are off');
    });

    test('an amended quote is edited before it goes out; a first draft is sent', () {
      expect(steps(_quote(QuoteStatus.sent, [_offer(1, [_goods]), _offer(2, [_goods], sent: false)])), [
        SalesStep.edit,
        SalesStep.send,
      ]);
      expect(steps(_quote(QuoteStatus.draft, [_offer(1, [_goods], sent: false)])), [SalesStep.send, SalesStep.edit]);
    });

    test('a sent quote waits for its answer; an ordered or invoiced one leads there; a declined one offers nothing', () {
      final offer = [_offer(1, [_goods])];
      expect(steps(_quote(QuoteStatus.sent, offer)), [SalesStep.recordAnswer]);
      const order = QuoteOrder(id: 'o', reference: 'ORD-1', cancelled: false);
      const cancelled = QuoteOrder(id: 'o', reference: 'ORD-1', cancelled: true);
      expect(steps(_quote(QuoteStatus.accepted, offer, order: order)), [SalesStep.openOrder]);
      expect(steps(_quote(QuoteStatus.accepted, offer, order: cancelled)), [SalesStep.createOrder, SalesStep.invoice]);
      expect(steps(_quote(QuoteStatus.converted, offer, invoiceId: 'i')), [SalesStep.openInvoice]);
      expect(steps(_quote(QuoteStatus.declined, offer)), isEmpty);
      expect(steps(_quote(QuoteStatus.cancelled, offer)), isEmpty);
    });

    test('the amounts of an amended quote stay those the customer has, whatever its draft still misses', () {
      final amended = _quote(QuoteStatus.sent, [_offer(1, [_goods]), _offer(2, [_goods], sent: false, missing: ['line_1_unit_price'])]);
      expect(amended.amendment?.revision, 2);
      expect(amended.saidTotals, _totals);
      final first = _quote(QuoteStatus.draft, [_offer(1, [_goods], sent: false)]);
      expect((first.amendment, first.saidTotals), (null, null));
    });
  });

  group('the steps of an order, the one that comes next first', () {
    List<SalesStep> steps(CustomerOrder order, {bool deliveries = true}) => orderSteps(order, deliveriesOn: deliveries);

    test('goods left are delivered first; all delivered, or services alone, are invoiced', () {
      expect(steps(_order(delivery: _left({'g': ('20', '0')}))), [SalesStep.deliver, SalesStep.invoice]);
      expect(steps(_order(delivery: _left({'g': ('20', '12')}))), [SalesStep.deliver, SalesStep.invoice]);
      expect(steps(_order(delivery: _left({'g': ('20', '20')}, state: OrderDeliveryState.complete))), [SalesStep.invoice]);
      expect(steps(_order(lines: [_service])), [SalesStep.invoice]);
      expect(steps(_order(delivery: _left({'g': ('20', '0')})), deliveries: false), [SalesStep.invoice]);
    });

    test('an invoiced order still delivers what is left, then leads to its invoice', () {
      expect(steps(_order(invoiced: true, delivery: _left({'g': ('20', '12')}))), [
        SalesStep.deliver,
        SalesStep.openInvoice,
      ]);
      expect(steps(_order(invoiced: true, delivery: _left({'g': ('20', '20')}))), [SalesStep.openInvoice]);
    });

    test('a return order moves no goods; a project order goes the way of a sales order; an unknown state is no delivery', () {
      final delivery = _left({'g': ('20', '0')});
      expect(steps(_order(type: OrderType.returnOrder, delivery: delivery)), isEmpty);
      expect(steps(_order(type: OrderType.project, delivery: delivery)), [SalesStep.deliver, SalesStep.invoice]);
      expect(steps(_order(delivery: _left({'g': ('20', '0')}, state: OrderDeliveryState.unknown))), [SalesStep.invoice]);
      expect(steps(_order(status: OrderStatus.cancelled, delivery: delivery)), isEmpty);
    });

    test('an amended order is edited before it is confirmed; a first draft is confirmed', () {
      final draft = _ordered(2, [_goods], confirmed: false);
      expect(steps(_order(revisions: [_ordered(1, [_goods]), draft])), [SalesStep.edit, SalesStep.confirm]);
      expect(steps(_order(status: OrderStatus.draft, revisions: [draft])), [SalesStep.confirm, SalesStep.edit]);
    });
  });

  group('one press for order, delivery and invoice', () {
    /// A line of [quantity] pieces of the item [item], wanted on [on].
    StandaloneLine stocked(String id, String quantity, {String? item, DateTime? on, String unit = 'C62'}) => StandaloneLine(
      lineId: id,
      description: 'Line $id',
      quantity: quantity,
      unitCode: unit,
      unitLabel: unit,
      unitPrice: '10',
      supply: 'goods',
      itemId: item,
      requestedOn: on,
    );
    final three = [stocked('a', '20', item: 'mug'), stocked('b', '5', item: 'mug'), stocked('c', '2', item: 'cap')];
    PlaceStock there(String item, String quantity, {String unit = 'C62'}) =>
        (itemId: item, variantId: null, quantity: ExactQuantity.parse(quantity), unit: unit);
    final enough = [there('mug', '10'), there('mug', '15'), there('cap', '2')];
    final whole = _left({'a': ('20', '0'), 'b': ('5', '0'), 'c': ('2', '0')});
    AllAtOnce? ofQuote(List<StandaloneLine> lines, {QuoteOrder? order, bool delivered = false}) => allAtOnceOfQuote(
      _quote(QuoteStatus.accepted, [_offer(1, lines)], order: order),
      delivered: delivered,
      today: _day,
    );
    AllAtOnce? ofOrder(CustomerOrder order) => allAtOnceOfOrder(order, today: _day);

    test('comes first when offered, the single steps beside it', () {
      final quote = _quote(QuoteStatus.accepted, [_offer(1, three)]);
      expect(quoteSteps(quote, ordersOn: true, allAtOnce: true), [
        SalesStep.allAtOnce,
        SalesStep.createOrder,
        SalesStep.invoice,
      ]);
      expect(quoteSteps(quote, ordersOn: false, allAtOnce: true), [SalesStep.invoice], reason: 'orders are off');
      final order = _order(lines: three, delivery: whole);
      expect(orderSteps(order, deliveriesOn: true, allAtOnce: true), [
        SalesStep.allAtOnce,
        SalesStep.deliver,
        SalesStep.invoice,
      ]);
      expect(orderSteps(order, deliveriesOn: false, allAtOnce: true), [SalesStep.invoice], reason: 'deliveries are off');
      expect(orderSteps(_order(invoiced: true, lines: three, delivery: whole), deliveriesOn: true, allAtOnce: true), [
        SalesStep.deliver,
        SalesStep.openInvoice,
      ]);
    });

    test('is for an accepted quote and a confirmed order, over what is left', () {
      expect(ofQuote(three)!.goods, hasLength(3));
      expect(ofQuote([...three, _service])!.goods, hasLength(3), reason: 'a service is only invoiced');
      expect(allAtOnceOfQuote(_quote(QuoteStatus.sent, [_offer(1, three)]), delivered: false, today: _day), isNull);
      expect(ofQuote([_service]), isNull, reason: 'nothing to hand over');
      expect(ofQuote(three, delivered: true), isNull, reason: 'the quote itself delivered already');
      expect(ofQuote(three, order: const QuoteOrder(id: 'o', reference: 'ORD-1', cancelled: true)), isNull);
      final part = ofOrder(_order(lines: three, delivery: _left({'a': ('20', '20'), 'b': ('5', '1'), 'c': ('2', '0')})))!;
      expect({for (final g in part.goods) g.line.lineId: g.left.text}, {'b': '4', 'c': '2'});
      expect(ofOrder(_order(lines: three, delivery: _left({'a': ('20', '20')}))), isNull, reason: 'nothing is left');
    });

    test('is not for a return, an advance, a later day, a line without its item, or two addresses', () {
      expect(ofOrder(_order(lines: three, delivery: whole)), isNotNull);
      expect(ofOrder(_order(type: OrderType.returnOrder, lines: three, delivery: whole)), isNull);
      for (final advance in const [
        OrderPayment(state: OrderPaymentState.unpaid, advanceMinor: 100),
        OrderPayment(state: OrderPaymentState.unpaid, advancePendingMinor: 100),
      ]) {
        expect(ofOrder(_order(lines: three, delivery: whole, payment: advance)), isNull);
      }
      expect(ofOrder(_order(lines: three, delivery: _left({'a': ('20', '0')}, state: OrderDeliveryState.unknown))), isNull);
      expect(ofQuote([stocked('a', '1', item: 'mug', on: _day.add(const Duration(days: 1)))]), isNull);
      expect(ofQuote([stocked('a', '1', item: 'mug', on: _day)]), isNotNull, reason: 'wanted today');
      expect(ofQuote([...three, _goods]), isNull, reason: 'free text has no stock');
    });

    test('needs enough of every item at the place, in the unit the stock counts in', () {
      final plan = ofQuote(three)!;
      expect(plan.itemIds, {'mug', 'cap'});
      expect(plan.coveredBy(enough), isTrue);
      expect(plan.coveredBy([there('mug', '24'), there('cap', '2')]), isFalse, reason: 'two lines of one item together');
      expect(plan.coveredBy([there('mug', '25')]), isFalse, reason: 'no cap lies there');
      expect(plan.coveredBy([there('mug', '25', unit: 'BX'), there('cap', '2')]), isFalse, reason: 'another unit');
    });
  });

  group('where an order stands', () {
    OrderStanding? standing(CustomerOrder order, {bool deliveries = true}) => orderStanding(order, deliveriesOn: deliveries);
    const paid = OrderPayment(state: OrderPaymentState.paid, invoiceId: 'i', paidMinor: 28800);

    test('one unit is added up over the lines, different units are counted as lines', () {
      final same = standing(_order(
        lines: [_goods, _line('h', quantity: '5')],
        delivery: _left({'g': ('20', '12'), 'h': ('5', '0')}),
      ))!;
      expect((same.delivered, same.ordered, same.countsLines), ('12', '25', false));
      final mixed = standing(_order(
        lines: [_goods, _line('h', quantity: '5', unit: 'KGM'), _line('i', quantity: '1', unit: 'KGM')],
        delivery: _left({'g': ('20', '20'), 'h': ('5', '5'), 'i': ('1', '0')}),
      ))!;
      expect((mixed.delivered, mixed.ordered, mixed.countsLines), ('2', '3', true));
    });

    test('done is everything delivered and paid; services alone say nothing of delivery', () {
      final all = _left({'g': ('20', '20')}, state: OrderDeliveryState.complete);
      expect(standing(_order(invoiced: true, payment: paid, delivery: all))!.done, isTrue);
      expect(standing(_order(delivery: all))!.done, isFalse);
      expect(standing(_order(invoiced: true, payment: paid, delivery: _left({'g': ('20', '1')})))!.done, isFalse);
      final service = standing(_order(lines: [_service], invoiced: true, payment: paid))!;
      expect((service.movesGoods, service.done), (false, true));
    });

    test('nothing is said of a draft, a cancelled or a return order, nor of a delivery state the app does not know', () {
      expect(standing(_order(status: OrderStatus.draft)), isNull);
      expect(standing(_order(status: OrderStatus.cancelled)), isNull);
      expect(standing(_order(type: OrderType.returnOrder)), isNull);
      expect(standing(_order(delivery: _left({'g': ('20', '0')}, state: OrderDeliveryState.unknown))), isNull);
    });
  });
}
