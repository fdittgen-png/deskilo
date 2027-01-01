// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery sheet over what is left of an order, opened from its page and from the one press that delivers and invoices.
import 'package:flutter/widgets.dart' show BuildContext;

import '../../domain/customer_order.dart';
import '../../domain/goods_delivery.dart';
import '../goods_delivery_sheet.dart';

/// Opens the delivery over what is left of [order], as the section of its goods does; true when it was made.
Future<bool> showOrderDeliverySheet(BuildContext context, {required String workspaceId, required CustomerOrder order}) {
  final inForce = order.current!;
  final labels = {for (final line in inForce.lines) line.lineId: line.description};
  return showGoodsDeliverySheet(
    context,
    document: (workspaceId: workspaceId, source: GoodsDeliverySource.order, sourceId: order.id),
    open: [
      for (final line in order.delivery!.lines)
        if (!line.left.isZero)
          DeliverableLine(
            lineId: line.lineId,
            label: labels[line.lineId] ?? '',
            ordered: line.ordered,
            delivered: line.delivered,
            credited: line.credited,
          ),
    ],
    delivery: order.delivery,
    destinations: lineDestinations(inForce.header.handover, inForce.lines),
  );
}
