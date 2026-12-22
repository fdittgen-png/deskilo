// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of an order on its page with what came of them and, for a buyer, "Record a delivery" on a sent or partly
// received order and "Record the supplier's bill" once goods were accepted. The form of a delivery is in
// purchase_order_receipt_form.dart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import '../purchase_order_stock_seam.dart';
import 'purchase_order_bill_action.dart';
import 'purchase_order_lines.dart';
import 'purchase_order_receipt_form.dart';

/// The lines of an order, what is in stock of them, and what is recorded next: a delivery, the supplier's bill.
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
    final goods = ref
        .watch(purchaseOrderStockSeamProvider)
        ?.orderGoods(context, ref, workspaceId: workspaceId, order: order, canWrite: canWrite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        PurchaseOrderLines(order: order, inStock: goods?.cells),
        ...?goods?.below,
        if (canWrite && order.receivable)
          OutlinedButton.icon(
            key: ValueKey('purchase-order-receive-${order.reference}'),
            onPressed: () =>
                PurchaseOrderReceiptForm.show(context, ref, workspaceId: workspaceId, order: order),
            icon: const Icon(Icons.inventory_2_outlined),
            label: Text(context.l10n.purchaseOrderReceive),
          ),
        if (canWrite && PurchaseOrderBillAction.chargeable(order))
          PurchaseOrderBillAction(order: order, workspaceId: workspaceId),
      ],
    );
  }
}
