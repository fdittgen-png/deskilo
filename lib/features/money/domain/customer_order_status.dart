// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the orders of a business stand, as the server reads them: how many
// orders each stored state holds, and the story of one order (who moved it and
// when). The server keeps the stored words (`draft` stays `draft`); only the
// screens choose how to say them. Nothing here decides a state.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'customer_order.dart';

/// Where an order stands, by the word the server stores. An order that was
/// confirmed is never deleted. The screens say [draft] as "Open".
enum OrderStatus {
  draft,
  confirmed,
  invoiced,
  cancelled;

  static OrderStatus? of(String wire) {
    for (final s in values) {
      if (s.name == wire) return s;
    }
    return null;
  }
}

/// How many orders of the business each stored state holds, over every order
/// whatever the list is filtered by. The order list's chips say these numbers.
@immutable
class OrderCounts {
  const OrderCounts({required this.draft, required this.confirmed, required this.invoiced, required this.cancelled});

  /// Reads the `counts` object `customer_orders_v1` answers; a state it does not name counts none.
  factory OrderCounts.fromJson(JsonReader r) => OrderCounts(
    draft: r.intOrNull('draft') ?? 0,
    confirmed: r.intOrNull('confirmed') ?? 0,
    invoiced: r.intOrNull('invoiced') ?? 0,
    cancelled: r.intOrNull('cancelled') ?? 0,
  );

  /// Counts the orders whose states are [statuses], one entry per order (the Demo's list).
  factory OrderCounts.tally(Iterable<OrderStatus> statuses) {
    int count(OrderStatus s) => statuses.where((x) => x == s).length;
    return OrderCounts(
      draft: count(OrderStatus.draft),
      confirmed: count(OrderStatus.confirmed),
      invoiced: count(OrderStatus.invoiced),
      cancelled: count(OrderStatus.cancelled),
    );
  }

  final int draft;
  final int confirmed;
  final int invoiced;
  final int cancelled;

  /// The number of orders in [status].
  int of(OrderStatus status) => switch (status) {
    OrderStatus.draft => draft,
    OrderStatus.confirmed => confirmed,
    OrderStatus.invoiced => invoiced,
    OrderStatus.cancelled => cancelled,
  };
}

/// The orders the list shows and the count of each state, read in one answer
/// so the chips and the rows never come from two different moments.
@immutable
class CustomerOrderList {
  const CustomerOrderList({required this.orders, this.counts});

  /// Reads the answer of `customer_orders_v1` asked with its counts. An array
  /// (a server that answers without them) still gives the orders; the counts
  /// are then null, and the chips say no number rather than a wrong one.
  factory CustomerOrderList.fromJson(Object? raw) {
    if (raw is List) return CustomerOrderList(orders: [for (final row in raw) CustomerOrder.fromJson(row)]);
    final r = JsonReader.of(raw, context: 'customer_orders_v1');
    return CustomerOrderList(
      orders: [for (final row in r.list('orders')) CustomerOrder.fromJson(row)],
      counts: switch (r.objectOrNull('counts')) {
        final c? => OrderCounts.fromJson(c),
        null => null,
      },
    );
  }

  final List<CustomerOrder> orders;

  /// Null when the server gave no counts.
  final OrderCounts? counts;
}

/// What happened to an order, as `customer_order_history_v1` names it. A word
/// this app does not know yet is [unknown]: it is shown generically and never
/// read as one of the others.
enum OrderEventKind {
  created,
  amended,
  confirmed,
  delivered,

  /// Somebody said who carries a delivery, or its tracking code.
  tracked,
  invoiced,

  /// The rest was closed: nothing more is delivered.
  closed,

  /// The rest is open again: a credit note was cancelled whose goods stay here.
  reopened,
  cancelled,
  unknown;

  /// The kind the server's [wire] word names, [unknown] for any other.
  static OrderEventKind of(String wire) {
    for (final k in values) {
      if (k != unknown && k.name == wire) return k;
    }
    return unknown;
  }
}

/// How many events of an order's history one page asks for.
const int orderHistoryPageSize = 20;

/// One page of an order's history, newest first, as `customer_order_history_v1` answers it asked by page.
@immutable
class OrderHistoryPage {
  const OrderHistoryPage({required this.events, this.next});

  /// Reads the answer {events, next}. Anything else is a shape the app does not read: said as a failure, never as an
  /// order nothing happened to.
  factory OrderHistoryPage.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'customer_order_history_v1');
    return OrderHistoryPage(
      events: [for (final row in r.requiredList('events')) OrderEvent.fromJson(row)],
      next: r.objectOrNull('next')?.json,
    );
  }

  final List<OrderEvent> events;

  /// The cursor of the page after this one, sent back as the server gave it; null when nothing is earlier.
  final Map<String, Object?>? next;
}

/// One step of an order's story: what happened, when, and the member who did it.
@immutable
class OrderEvent {
  const OrderEvent({
    required this.kind,
    required this.at,
    this.memberId,
    this.actor,
    this.revision,
    this.reason,
    this.invoiceNumber,
    this.deliveryId,
  });

  /// Reads one event of the history; the keys an event does not carry stay null.
  factory OrderEvent.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'customer order event');
    return OrderEvent(
      kind: OrderEventKind.of(r.string('kind')),
      at: r.dateTime('at'),
      memberId: r.stringOrNull('member_id'),
      actor: r.stringOrNull('actor'),
      revision: r.intOrNull('revision'),
      reason: r.stringOrNull('reason'),
      invoiceNumber: r.stringOrNull('invoice_number'),
      deliveryId: r.stringOrNull('delivery_id'),
    );
  }

  final OrderEventKind kind;
  final DateTime at;

  /// The member who acted; null when the row that says it names nobody of the business.
  final String? memberId;

  /// That member's name, as the server read it; null when it knows none.
  final String? actor;

  /// The delivery that was made, or whose carrier was said.
  final String? deliveryId;

  /// The revision a creation, an amendment or a confirmation is about.
  final int? revision;

  /// Why a cancelled order was cancelled, or a rest closed.
  final String? reason;

  /// The number of the invoice the order became.
  final String? invoiceNumber;
}

/// Where a confirmed order stands: how much of its goods left, and what its invoice still asks.
@immutable
class OrderStanding {
  const OrderStanding({
    required this.payment,
    this.delivered,
    this.ordered,
    this.left,
    this.countsLines = false,
    this.allDelivered = true,
    this.invoice,
  });

  /// How much left and how much was ordered: pieces of one unit, or whole lines while [countsLines]. Null when the order
  /// delivers no goods.
  final String? delivered;
  final String? ordered;

  /// How much is left to deliver, counted the same way.
  final String? left;

  /// Whether the goods lie in different units, which are never added up, so that lines are counted.
  final bool countsLines;

  /// Whether nothing is left to deliver; true for an order that delivers no goods.
  final bool allDelivered;

  /// The order's invoice; null while it has none.
  final ({String id, String? number})? invoice;

  /// What was paid of that invoice and what is open.
  final OrderPayment payment;

  /// Whether the order delivers goods, so that something is said of them.
  bool get movesGoods => ordered != null;

  /// Whether nothing is left to do: all delivered, and the invoice paid or its rest given up.
  bool get done =>
      allDelivered &&
      invoice != null &&
      (payment.state == OrderPaymentState.paid || payment.state == OrderPaymentState.givenUp);
}

/// Where [order] stands, from the server's own figures; null when there is nothing to say of it: it is not confirmed, was
/// cancelled, takes goods back, or its delivery is in a state this app does not know. With [deliveriesOn] false nothing
/// is said of goods.
OrderStanding? orderStanding(CustomerOrder order, {required bool deliveriesOn}) {
  final stands = order.status == OrderStatus.confirmed || order.status == OrderStatus.invoiced;
  final delivery = deliveriesOn ? order.delivery : null;
  if (!stands || !order.movesGoods || delivery?.state == OrderDeliveryState.unknown) return null;
  final goods = delivery?.lines ?? const <OrderDeliveryLine>[];
  if (goods.isEmpty) return OrderStanding(payment: order.payment, invoice: order.invoice);
  final count = countGoods([
    for (final l in goods) (lineId: l.lineId, ordered: l.ordered, delivered: l.delivered, left: l.left),
  ], order.current?.lines ?? const []);
  return OrderStanding(
    delivered: count.delivered,
    ordered: count.ordered,
    left: count.left,
    countsLines: count.countsLines,
    allDelivered: order.closed != null || goods.every((l) => l.left.isZero),
    invoice: order.invoice,
    payment: order.payment,
  );
}

/// How much of the goods of a quote or an order left and how much stays: pieces of one unit, or whole lines while
/// [countsLines].
typedef GoodsCount = ({String delivered, String ordered, String left, bool countsLines});

/// Counts [goods], whose units the document's [lines] name: goods in different units are never added up, their lines are
/// counted.
GoodsCount countGoods(
  List<({String lineId, ExactQuantity ordered, ExactQuantity delivered, ExactQuantity left})> goods,
  Iterable<StandaloneLine> lines,
) {
  final units = {for (final line in lines) ?line.lineId: (line.unitCode, line.unitLabel)};
  // a line whose unit is not known is not added to another
  final oneUnit = goods.length == 1 || (goods.map((l) => units[l.lineId]).toSet().length == 1 && units[goods.first.lineId] != null);
  String sum(Iterable<ExactQuantity> parts) => parts.fold(ExactQuantity.zero, (total, part) => total + part).text;
  return (
    delivered: oneUnit ? sum(goods.map((l) => l.delivered)) : '${goods.where((l) => l.left.isZero).length}',
    ordered: oneUnit ? sum(goods.map((l) => l.ordered)) : '${goods.length}',
    left: oneUnit ? sum(goods.map((l) => l.left)) : '${goods.where((l) => !l.left.isZero).length}',
    countsLines: !oneUnit,
  );
}
