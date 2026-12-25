// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The supplier's bills on the page of an order: the ones recorded for it, each with the way to it, and the way to record
// one once goods were accepted.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_order.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/purchase_providers.dart';
import 'purchase_dialogs.dart' show showPurchaseBillDialog;
import 'purchase_labels.dart';

/// The bills and credit notes that name [order], each on a line that opens it; a withdrawn one is left out. For whoever
/// [canWrite], "Record the supplier's bill" follows once something of the order was accepted and while no bill names it. It is the
/// filled button of the page once the order arrived whole: nothing else is left to do with it. Bills that could not be read are
/// said, with "Try again": the button would claim that there is none.
class PurchaseOrderBillAction extends ConsumerWidget {
  const PurchaseOrderBillAction({required this.order, required this.workspaceId, required this.canWrite, super.key});

  final PurchaseOrder order;
  final String workspaceId;

  /// Whether the person may record a bill.
  final bool canWrite;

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

  /// Opens [bill] at its own address over the order, so Back returns here at every width, and reads the bills again then:
  /// it may have been approved or withdrawn there.
  Future<void> _open(BuildContext context, MatchBill bill) async {
    final providers = ProviderScope.containerOf(context, listen: false);
    await visitRecordOver(context, '/money/purchases/doc/${Uri.encodeComponent(bill.id)}');
    providers.invalidate(orderBillsProvider((workspaceId: workspaceId, orderId: order.id)));
  }

  /// The line that names [bill]: what it is and its number, then its state and what it comes to.
  Widget _named(BuildContext context, MatchBill bill) {
    final l10n = context.l10n;
    final state = purchaseStateLabel(l10n, PurchaseState.of(bill.stateWire), wire: bill.stateWire);
    return ListTile(
      key: ValueKey('purchase-order-bill-open-${bill.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(bill.credit ? Icons.assignment_return_outlined : Icons.receipt_long_outlined),
      title: Text(purchaseNumberText(l10n, bill.credit ? PurchaseKind.creditNote : PurchaseKind.bill, bill.reference)),
      subtitle: Text([state, appFormatOf(context).moneyIn(bill.currency).formatMinor(bill.grossCents)].join(' · ')),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(context, bill),
    );
  }

  /// The way to record the bill; [order] arrived whole makes it the page's main button.
  Widget _recordButton(BuildContext context) {
    final key = ValueKey('purchase-order-bill-${order.reference}');
    const icon = Icon(Icons.receipt_long_outlined);
    final label = Text(context.l10n.bankOutRecordBill);
    void record() => _record(context);
    return order.state == PurchaseOrderState.received
        ? FilledButton.icon(key: key, onPressed: record, icon: icon, label: label)
        : OutlinedButton.icon(key: key, onPressed: record, icon: icon, label: label);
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
    final read = bills.value;
    if (read == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final b in read.bills)
          if (!b.withdrawn) _named(context, b),
        if (canWrite && !bills.isLoading && !read.billed && chargeable(order)) _recordButton(context),
      ],
    );
  }
}
