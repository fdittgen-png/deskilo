// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sales order as its row in the list says it. It is no [CustomerOrder]: the revisions, the lines and the deliveries are read
// with the order itself, and nothing that needs them can take a row for it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'customer_order.dart';
import 'customer_quote.dart' show QuoteTotals;
import 'order_next_step.dart';
import 'sales_list.dart' show SalesListRules, salesListPageOf;

/// How much of an order's goods left: the state, and the pieces or the lines it is counted in.
@immutable
class OrderRowDelivery {
  const OrderRowDelivery({required this.state, this.stateWord, this.count});

  final OrderDeliveryState state;

  /// The state in the server's own word, for one this app does not know.
  final String? stateWord;

  /// Null where the order has no goods to count.
  final GoodsCount? count;
}

/// What the list shows of an order.
@immutable
class CustomerOrderRow {
  const CustomerOrderRow({
    required this.id,
    required this.subjectId,
    required this.status,
    this.customerName = '',
    this.reference,
    this.type = OrderType.sales,
    this.amendment,
    this.closed,
    this.requestedOn,
    this.shipOn,
    this.currency,
    this.totals,
    this.incomplete = false,
    this.late = false,
    this.goodsToDeliver = false,
    this.delivery,
    this.invoice,
    this.payment = OrderPayment.none,
  });

  /// A row as the server answers it.
  factory CustomerOrderRow.fromJson(JsonReader r) => CustomerOrderRow(
    id: r.string('order_id'),
    subjectId: r.string('subject_id'),
    customerName: r.stringOr('customer_name'),
    reference: r.stringOrNull('reference'),
    status: OrderStatus.of(r.string('status')) ?? (throw FormatException('unknown order status: ${r.string('status')}')),
    type: OrderType.of(r.stringOrNull(OrderTypeKeys.type)),
    amendment: r.intOrNull('amendment'),
    closed: OrderClosedRest.fromJson(r.objectOrNull('closed')),
    requestedOn: r.dateTimeOrNull('requested_on'),
    shipOn: r.dateTimeOrNull('ship_confirmed_on'),
    currency: r.stringOrNull('currency'),
    totals: rowTotals(r),
    incomplete: r.isTrue('incomplete'),
    late: r.isTrue('late'),
    goodsToDeliver: r.isTrue('goods_to_deliver'),
    delivery: switch (r.objectOrNull('delivery')) {
      final d? => OrderRowDelivery(
        state: OrderDeliveryState.of(d.string('state')),
        stateWord: d.string('state'),
        count: (
          delivered: d.string('delivered'),
          ordered: d.string('ordered'),
          left: d.string('left'),
          countsLines: d.isTrue('counts_lines'),
        ),
      ),
      null => null,
    },
    invoice: switch (r.objectOrNull('invoicing')) {
      final i? => (id: i.string('invoice_id'), number: i.stringOrNull('number')),
      null => null,
    },
    payment: OrderPayment.fromJson(r.objectOrNull('payment')),
  );

  /// The row of a whole [order], its customer called [customerName].
  factory CustomerOrderRow.of(CustomerOrder order, {String customerName = ''}) {
    final delivery = order.delivery;
    return CustomerOrderRow(
      id: order.id,
      subjectId: order.subjectId,
      customerName: customerName,
      reference: order.reference,
      status: order.status,
      type: order.type,
      amendment: order.amendment?.revision,
      closed: order.closed,
      requestedOn: order.shown?.requestedOn,
      shipOn: order.ship.shipOn,
      currency: order.shown?.currency,
      totals: order.saidTotals,
      incomplete: order.shown?.missing.isNotEmpty ?? false,
      late: order.ship.late,
      goodsToDeliver: order.goodsToDeliver,
      delivery: delivery == null
          ? null
          : OrderRowDelivery(
              state: delivery.state,
              stateWord: delivery.stateWord,
              count: delivery.lines.isEmpty
                  ? null
                  : countGoods([
                      for (final l in delivery.lines)
                        (lineId: l.lineId, ordered: l.ordered, delivered: l.delivered, left: l.left),
                    ], order.current?.lines ?? const []),
            ),
      invoice: order.invoice,
      payment: order.payment,
    );
  }

  final String id;
  final String subjectId;

  /// The customer as the server names them.
  final String customerName;
  final String? reference;
  final OrderStatus status;
  final OrderType type;

  /// The revision being written while another is in force.
  final int? amendment;
  final OrderClosedRest? closed;
  final DateTime? requestedOn;
  final DateTime? shipOn;
  final String? currency;

  /// Null while nobody knows what the order comes to.
  final QuoteTotals? totals;

  /// A draft that misses something has no total yet.
  final bool incomplete;
  final bool late;
  final bool goodsToDeliver;
  final OrderRowDelivery? delivery;
  final ({String id, String? number})? invoice;
  final OrderPayment payment;
}

/// What a row of either list comes to; null while nobody knows.
QuoteTotals? rowTotals(JsonReader r) => switch (r.objectOrNull('totals')) {
  final t? => QuoteTotals(totalCents: t.integer('total_cents'), currency: t.string('currency')),
  null => null,
};

/// Where an order stands, out of its [row]: its goods where they are counted, its invoice and its payment; null for one that is
/// not confirmed, a return, and one whose delivery this app cannot read.
OrderStanding? orderRowStanding(CustomerOrderRow row, {required bool deliveriesOn}) {
  final stands = row.status == OrderStatus.confirmed || row.status == OrderStatus.invoiced;
  final delivery = deliveriesOn ? row.delivery : null;
  if (!stands || row.type == OrderType.returnOrder || delivery?.state == OrderDeliveryState.unknown) return null;
  final count = delivery?.count;
  if (count == null) return OrderStanding(payment: row.payment, invoice: row.invoice);
  return OrderStanding(
    delivered: count.delivered,
    ordered: count.ordered,
    left: count.left,
    countsLines: count.countsLines,
    allDelivered: row.closed != null || ExactQuantity.parse(count.left).isZero,
    invoice: row.invoice,
    payment: row.payment,
  );
}

/// How a page is made of whole orders.
final _rules = SalesListRules<CustomerOrder>(
  id: (o) => o.id,
  subject: (o) => o.subjectId,
  reference: (o) => o.reference,
  total: (o) => switch (o.saidTotals) {
    final t? => (currency: t.currency, minor: t.totalCents),
    null => null,
  },
  counted: {
    for (final status in OrderStatus.values) status.name: (o) => o.status == status,
    'to-deliver': (o) => o.goodsToDeliver,
    'part-delivered': (o) => o.delivery?.state == OrderDeliveryState.partial,
    'late': (o) => o.ship.late,
  },
  keeps: (o, query) =>
      (query.type == null || o.type.wire == query.type) && (query.projectId == null || o.projectId == query.projectId),
  sorts: {
    'type': (o) => o.type.index,
    'state': (o) => o.status.index,
    'delivery': (o) => switch (o.delivery?.state) { null || OrderDeliveryState.unknown => null, final state => state.index },
    'payment': (o) => o.payment.state.index,
    'wanted-by': (o) => o.shown?.requestedOn?.millisecondsSinceEpoch,
    'ships-on': (o) => o.ship.shipOn?.millisecondsSinceEpoch,
    'total': (o) => o.saidTotals?.totalCents,
  },
);

/// The page an order list asks for, made of [all] its orders: for the Demo and for a server that answers only whole orders.
SalesListPage<CustomerOrderRow> orderPageOf(
  List<CustomerOrder> all,
  SalesListQuery query, {
  Map<String, Object?>? after,
  int limit = salesListPageSize,
  SalesListKnown known = nothingKnown,
}) => salesListPageOf(
  all,
  query,
  rules: _rules,
  names: known.names,
  after: after,
  limit: limit,
).shownAs((o) => CustomerOrderRow.of(o, customerName: known.names[o.subjectId] ?? ''));
