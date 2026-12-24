// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's closing of the rest of a sales order, with the server's refusals.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/money/domain/customer_order.dart';
import '../../../features/money/domain/order_closed_rest.dart';
import 'fake_customer_order_rows.dart';

/// The refusal of a closing for [word].
OrderRefusal _kept(String word, [int? minor]) =>
    OrderRefusal(OrderRefusalKind.restKept, missing: [word, if (minor != null) '$minor']);

/// Closes the rest of [o], of which [delivery] says what left, and answers the number of the revision that holds what
/// was delivered: a goods line of which nothing left goes, every other line stays. [freeze] prices and confirms it.
int demoCloseRest(
  DemoOrderRow o,
  OrderDelivery? delivery, {
  required int revision,
  required String reason,
  required String requestId,
  required void Function(DemoOrderRevision) freeze,
}) {
  if (reason.isEmpty) throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['reason']);
  if (o.kind.type == OrderType.returnOrder) throw const OrderRefusal(OrderRefusalKind.returnNotMoved);
  if (o.closed != null) throw _kept(RestRefusalWords.closed);
  if (o.invoice != null) throw _kept(RestRefusalWords.invoiced);
  final last = o.revisions.last;
  if (o.status != OrderStatus.confirmed || !last.confirmed) throw const OrderRefusal(OrderRefusalKind.state);
  if (last.revision != revision) throw const OrderRefusal(OrderRefusalKind.stale);
  final goods = delivery?.lines ?? const <OrderDeliveryLine>[];
  if (delivery != null && goods.every((l) => l.left <= ExactQuantity.zero)) throw _kept(RestRefusalWords.nothingLeft);
  if (goods.every((l) => l.delivered <= ExactQuantity.zero)) throw _kept(RestRefusalWords.nothingDelivered);

  final rest = DemoOrderRevision(last.revision + 1, last.orderedOn, [
    for (final l in last.lines)
      if (delivery?.line(l.lineId ?? '') case final part?) ...[
        if (part.delivered > ExactQuantity.zero) l.copyWith(quantity: part.delivered.toString()),
      ] else
        l,
  ])
    ..requestedOn = last.requestedOn
    ..buyerReference = last.buyerReference
    ..notes = last.notes
    ..termsProfileId = last.termsProfileId
    ..header = {...last.header}
    ..origins = {...last.origins};
  freeze(rest);
  final over = o.advances.fold<int>(0, (sum, a) => sum + a.amountMinor) - rest.totalCents;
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
