// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's closing of the rest of a sales order, with the server's refusals.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'demo_document_charges.dart' show demoChargesReshared;
import 'demo_orders_domain.dart';
import 'fake_customer_order_rows.dart';

/// The refusal of a closing for [word].
OrderRefusal _kept(String word, [int? minor]) =>
    OrderRefusal(OrderRefusalKind.restKept, missing: [word, if (minor != null) '$minor']);

/// The revision [o] has once its rest is closed: a goods line of which nothing left goes, one of which something left holds
/// that, and the charges that follow the goods are shared again over them. [delivery] says what left and [freeze] prices and
/// confirms it. The closing and its preview both ask here, so they cannot differ. It is refused unless [revision] is in force.
DemoOrderRevision _restOf(
  DemoOrderRow o,
  OrderDelivery? delivery, {
  required int revision,
  required void Function(DemoOrderRevision) freeze,
}) {
  if (o.kind.type == OrderType.returnOrder) throw const OrderRefusal(OrderRefusalKind.returnNotMoved);
  if (o.closed != null) throw _kept(RestRefusalWords.closed);
  if (o.invoice != null) throw _kept(RestRefusalWords.invoiced);
  final last = o.revisions.last;
  if (o.status != OrderStatus.confirmed || !last.confirmed) throw const OrderRefusal(OrderRefusalKind.state);
  if (last.revision != revision) throw const OrderRefusal(OrderRefusalKind.stale);
  final goods = delivery?.lines ?? const <OrderDeliveryLine>[];
  if (delivery != null && goods.every((l) => l.left <= ExactQuantity.zero)) throw _kept(RestRefusalWords.nothingLeft);
  if (goods.every((l) => l.delivered <= ExactQuantity.zero)) throw _kept(RestRefusalWords.nothingDelivered);

  final rest = DemoOrderRevision(last.revision + 1, last.orderedOn, demoChargesReshared([
    for (final l in last.lines)
      if (delivery?.line(l.lineId ?? '') case final part?) ...[
        if (part.delivered > ExactQuantity.zero) l.copyWith(quantity: part.delivered.toString()),
      ] else
        l,
  ]))
    ..requestedOn = last.requestedOn
    ..buyerReference = last.buyerReference
    ..notes = last.notes
    ..termsProfileId = last.termsProfileId
    ..customerCodes = last.customerCodes
    ..header = {...last.header}
    ..origins = {...last.origins};
  freeze(rest);
  return rest;
}

/// What closing the rest of [o] at [revision] would make of its total, in the order's own currency or else in [currency].
/// Nothing is kept.
OrderRestPreview demoPreviewRest(
  DemoOrderRow o,
  OrderDelivery? delivery, {
  required int revision,
  required String currency,
  required void Function(DemoOrderRevision) freeze,
}) {
  final rest = _restOf(o, delivery, revision: revision, freeze: freeze);
  return OrderRestPreview(
    revision: revision,
    totalBefore: o.revisions.last.totalCents,
    totalAfter: rest.totalCents,
    currency: rest.currencyOr(currency),
  );
}

/// Closes the rest of [o], of which [delivery] says what left, and answers the number of the revision that holds what
/// was delivered. [freeze] prices and confirms it. [seen] is the revision and the total the person saw: another total means that
/// goods left since, and nothing is closed. [prepaidMinor] is what was paid or asked in advance, deposits included, as the
/// space's money counts it; without one the payments of the order count.
int demoCloseRest(
  DemoOrderRow o,
  OrderDelivery? delivery, {
  required ({int revision, int? totalMinor}) seen,
  required ({String reason, String requestId}) request,
  required void Function(DemoOrderRevision) freeze,
  int? prepaidMinor,
}) {
  final (:reason, :requestId) = request;
  if (reason.isEmpty) throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['reason']);
  final rest = _restOf(o, delivery, revision: seen.revision, freeze: freeze);
  if (seen.totalMinor != null && seen.totalMinor != rest.totalCents) throw const OrderRefusal(OrderRefusalKind.stale);
  final last = o.revisions.last;
  final over = (prepaidMinor ?? o.advances.fold<int>(0, (sum, a) => sum + a.amountMinor)) - rest.totalCents;
  if (over > 0) throw _kept(RestRefusalWords.advance, over);
  last.superseded = true;
  o
    ..revisions.add(rest)
    ..closed = (
      reason: reason,
      requestId: requestId,
      count: restCountOf([
        for (final l in last.lines)
          if (delivery?.line(l.lineId ?? '') case final part?)
            (unit: l.unitCode, done: part.delivered, ordered: part.ordered),
      ]),
    );
  return rest.revision;
}
