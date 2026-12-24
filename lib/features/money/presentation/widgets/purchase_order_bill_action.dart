// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from an order whose goods were accepted to the supplier's bill for them.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/purchase_order.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/purchase_providers.dart';
import 'purchase_dialogs.dart' show showPurchaseBillDialog;

/// "Record the supplier's bill" on [order], once something of it was accepted and while no bill names it; nothing
/// otherwise. It is the filled button of the page once the order arrived whole: nothing else is left to do with it. Bills that could not be read are said, with "Try again": the button would claim that there is none.
class PurchaseOrderBillAction extends ConsumerWidget {
  const PurchaseOrderBillAction({required this.order, required this.workspaceId, super.key});

  final PurchaseOrder order;
  final String workspaceId;

  /// Whether a bill can charge [order]: goods were accepted, and it was not cancelled since.
  static bool chargeable(PurchaseOrder order) =>
      order.state != PurchaseOrderState.cancelled && order.lines.any((l) => l.receivedQuantity > ExactQuantity.zero);

  /// Opens the bill form with the order and its supplier chosen, and reads the bills again once one was saved.
  Future<void> _record(BuildContext context) async {
    // the app's providers: the page under the form may be built again while it is open
    final providers = ProviderScope.containerOf(context, listen: false);
    final saved = await showPurchaseBillDialog(context, workspaceId, order: order);
    if (!(saved ?? false)) return;
    providers
      ..invalidate(purchasesProvider(workspaceId))
      ..invalidate(orderBillsProvider((workspaceId: workspaceId, orderId: order.id)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = orderBillsProvider((workspaceId: workspaceId, orderId: order.id));
    final bills = ref.watch(provider);
    if (bills.error case final error?) {
      return ReadFailureBanner(
        error: error,
        onRetry: () => ref.invalidate(provider),
        retryKey: const ValueKey('purchase-order-bill-retry'),
      );
    }
    if (bills.isLoading || (bills.value?.billed ?? true)) return const SizedBox.shrink();
    final key = ValueKey('purchase-order-bill-${order.reference}');
    const icon = Icon(Icons.receipt_long_outlined);
    final label = Text(context.l10n.bankOutRecordBill);
    void record() => _record(context);
    return order.state == PurchaseOrderState.received
        ? FilledButton.icon(key: key, onPressed: record, icon: icon, label: label)
        : OutlinedButton.icon(key: key, onPressed: record, icon: icon, label: label);
  }
}
