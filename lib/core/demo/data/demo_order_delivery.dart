// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a Demo order delivered and what is left, as customer_order_delivery and order_backlog_v1 answer it, and the refusals
// of a delivery that a stop does not let leave, as order_delivery_policy_check raises them.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../codes/dk_code.dart';
import 'demo_orders_domain.dart';
import 'fake_customer_order_rows.dart';

/// What the deliveries of an order (and of its invoice, when it has one) took out of each line, by line identity.
typedef DemoDeliveredOf = Map<String, ExactQuantity> Function(String orderId, String? invoiceId);

/// The delivery of the order [o]: by its revision in force, each goods line with what [taken] says left of it, all of it
/// when the order is [settled], and what was [credited] before it left, and whether a part may leave under what its customer gives ([customer]). Null for an order
/// that delivers no goods.
OrderDelivery? demoOrderDelivery(
  DemoOrderRow o, {
  required Map<String, ExactQuantity> taken,
  Map<String, ExactQuantity> credited = const {},
  required bool settled,
  required PartialDelivery customer,
}) {
  final inForce = o.revisions.where((r) => r.confirmed && !r.superseded).lastOrNull;
  if (inForce == null ||
      o.kind.type == OrderType.returnOrder ||
      !const {OrderStatus.confirmed, OrderStatus.invoiced}.contains(o.status)) {
    return null;
  }
  final order = customer.under(
    SalesPolicySource.order,
    own: CustomerOrderHeader(inForce.header).policies.partialDelivery,
  );
  final said = {for (final l in inForce.lines) l.lineId: l.policies.partialDelivery};
  final lines = [
    for (final l in goodsLinesOfQuote(inForce.lines))
      _line(
        DeliverableLine(
          lineId: l.lineId,
          label: l.label,
          ordered: l.quantity,
          delivered: settled ? l.quantity : taken[l.lineId] ?? ExactQuantity.zero,
          credited: settled ? null : credited[l.lineId],
        ),
        order,
        order.under(SalesPolicySource.line, own: said[l.lineId]),
      ),
  ];
  if (lines.isEmpty) return null;
  return OrderDelivery(
    state: lines.every((l) => l.left.isZero)
        ? OrderDeliveryState.complete
        : lines.every((l) => l.delivered.isZero)
        ? OrderDeliveryState.none
        : OrderDeliveryState.partial,
    lines: lines,
  );
}

/// The line [l] under what the [order] and the line itself ([partial]) say.
OrderDeliveryLine _line(DeliverableLine l, PartialDelivery order, PartialDelivery partial) => OrderDeliveryLine(
  lineId: l.lineId,
  ordered: l.ordered,
  delivered: l.delivered,
  left: l.left,
  credited: l.credited,
  partial: partial,
  together: !partial.allowed && !order.allowed,
);

/// The `delivery` of an order's JSON.
Map<String, Object?>? demoOrderDeliveryJson(OrderDelivery? delivery) => delivery == null
    ? null
    : {
        'state': delivery.state.name,
        'lines': [for (final l in delivery.lines) _lineJson(l)],
      };

/// One line of it, as the backlog's rows hold it too.
Map<String, Object?> _lineJson(OrderDeliveryLine l) => {
  'line_id': l.lineId,
  'ordered': l.ordered.text,
  'delivered': l.delivered.text,
  'left': l.left.text,
  'credited': (l.credited ?? ExactQuantity.zero).text,
  'allowed': l.partial.allowed,
  'source': l.partial.source.wire,
  'together': l.together,
};

/// The code the server refuses a delivery of [asked] with, given the order's [delivery] and the address each line goes to
/// ([to]); null when no stop is against it. An order without partial delivery leaves in one delivery to each address.
String? demoDeliveryStopped(
  OrderDelivery? delivery,
  Map<String, ExactQuantity> asked, [
  Map<String, HandoverAddress> to = const {},
]) {
  final due = [for (final l in delivery?.lines ?? const <OrderDeliveryLine>[]) if (!l.left.isZero) l];
  if (due.any((l) => !l.partial.allowed && (asked[l.lineId] ?? l.left) < l.left)) return DkCode.dkj05;
  final places = {for (final id in asked.keys) to[id]?.place};
  if (due.any((l) => l.together && !asked.containsKey(l.lineId) && places.contains(to[l.lineId]?.place))) {
    return DkCode.dkj06;
  }
  return places.length > 1 ? DkCode.dkj07 : null;
}

/// The lines of the orders [orders] with something left, the earliest day wanted first, as `order_backlog_v1` answers.
List<OrderBacklogLine> demoOrderBacklog(Iterable<({DemoOrderRow order, OrderDelivery? delivery})> orders) {
  final rows = [
    for (final (:order, :delivery) in orders)
      for (final l in delivery?.lines ?? const <OrderDeliveryLine>[])
        if (!l.left.isZero) _backlogLine(order, l),
  ];
  // a line nobody named a day for comes last
  final last = DateTime(9999);
  return rows..sort((a, b) => (a.requestedOn ?? last).compareTo(b.requestedOn ?? last));
}

OrderBacklogLine _backlogLine(DemoOrderRow o, OrderDeliveryLine l) {
  final inForce = o.revisions.lastWhere((r) => r.confirmed && !r.superseded);
  final entered = inForce.lines.firstWhere((e) => e.lineId == l.lineId);
  return OrderBacklogLine(
    orderId: o.id,
    reference: o.reference ?? '',
    subjectId: o.subjectId,
    description: entered.description,
    unitLabel: entered.unitLabel,
    requestedOn: inForce.requestedOn ?? entered.requestedOn,
    line: l,
  );
}
