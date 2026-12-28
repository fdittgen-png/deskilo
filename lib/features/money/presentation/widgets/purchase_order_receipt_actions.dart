// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of an order on its page with what came of them and, for a buyer, "Record a delivery" on a sent or partly
// received order and "Record the supplier's bill" once goods were accepted; the bills recorded for the order are named to whoever
// may read them. The form of a delivery is in
// purchase_order_receipt_form.dart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../domain/money_tool_rights.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import '../purchase_order_stock_seam.dart';
import '../screens/money_view_data.dart';
import 'purchase_goods_again.dart';
import 'purchase_order_bill_action.dart';
import 'purchase_order_lines.dart';
import 'purchase_order_receive_button.dart';
import 'supplier_credit_note_opener.dart';

/// The lines of an order, what is in stock of them, the bills recorded for it, and what is recorded next: a delivery, the supplier's bill.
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
    final readsBills = canWrite || MoneyViewData.purchasePermissionNames(ref).any(MoneyToolRights.orderBills.contains);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        PurchaseOrderLines(order: order, inStock: goods?.cells),
        ...?goods?.below,
        if (canWrite && order.receivable) PurchaseOrderReceiveButton(order: order, workspaceId: workspaceId),
        if (canWrite && PurchaseGoodsAgainActions.offered(order))
          PurchaseGoodsAgainActions(order: order, workspaceId: workspaceId),
        // a draft is not at the supplier yet: no bill can name it
        if (readsBills && order.state != PurchaseOrderState.draft)
          PurchaseOrderBillAction(order: order, workspaceId: workspaceId, canWrite: canWrite),
        if (canWrite && PurchaseOrderCreditAction.rejected(order))
          PurchaseOrderCreditAction(order: order, workspaceId: workspaceId),
      ],
    );
  }
}
