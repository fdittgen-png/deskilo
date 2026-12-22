// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What arrived of an order, on its card: each line received so far against what was ordered, with its unit, and, for a
// buyer, "record a delivery" on a sent or partly received order. The form is in purchase_order_receipt_form.dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import '../purchase_order_stock_seam.dart';
import 'purchase_labels.dart';
import 'purchase_order_receipt_form.dart';

/// What arrived of an order, and the button that records a delivery of it.
class PurchaseOrderReceiptActions extends ConsumerWidget {
  const PurchaseOrderReceiptActions({
    required this.order,
    required this.workspaceId,
    required this.canWrite,
    super.key,
  });

  final PurchaseOrder order;
  final String workspaceId;
  final bool canWrite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final shown =
        order.state != PurchaseOrderState.draft &&
        order.state != PurchaseOrderState.cancelled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (shown || order.lines.any((l) => l.receivedQuantity > ExactQuantity.zero))
          for (final l in order.lines)
            Text(
              [
                purchaseOrderReceivedText(l10n, format, l),
                if (l.rejectedQuantity > ExactQuantity.zero) l10n.purchaseOrderLineRejected(purchaseQuantityInUnit(l10n, format.quantity(l.rejectedQuantity), l.unit)),
              ].join(' · '),
              key: ValueKey(
                'purchase-order-received-${order.reference}-${l.lineNo}',
              ),
            ),
        // #4171 -- what of each delivery is put away into stock, if asked for.
        if (canWrite)
          ?ref.watch(purchaseOrderStockSeamProvider)?.deliveryActions(
            context,
            ref,
            workspaceId: workspaceId,
            order: order,
          ),
        // #4173 -- the goods put away against this order, each opening its movement.
        if (shown)
          ?ref.watch(purchaseOrderStockSeamProvider)?.goodsOfDocument(
            context,
            ref,
            workspaceId: workspaceId,
            kind: 'order',
            id: order.id,
          ),
        if (canWrite && order.receivable)
          OutlinedButton.icon(
            key: ValueKey('purchase-order-receive-${order.reference}'),
            onPressed: () =>
                PurchaseOrderReceiptForm.show(context, ref, workspaceId: workspaceId, order: order),
            icon: const Icon(Icons.inventory_2_outlined),
            label: Text(l10n.purchaseOrderReceive),
          ),
      ],
    );
  }
}
