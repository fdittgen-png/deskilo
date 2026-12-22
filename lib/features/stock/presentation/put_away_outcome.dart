// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server holds of an order's deliveries and their put-away, as the order's page and the delivery form show it:
// the lines of each delivery with what is put away, a failed read said as one, and the check of a put-away whose answer
// was lost.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../money/domain/purchase_order.dart';
import '../../money/domain/purchase_order_receipt.dart';
import '../../money/presentation/widgets/delivery_outcome_check.dart';
import '../../money/providers/purchase_order_providers.dart';
import '../domain/put_away_progress.dart';
import '../domain/stock_receiving.dart';
import '../providers/stock_providers.dart';
import 'stock_read_failed.dart';

/// Asks again what is put away of the order [orderId] and which goods are linked to it. It reads through the app's
/// [providers], so it also works after the page that opened a form was built again.
void readPutAwayAgain(ProviderContainer providers, {required String workspaceId, required String orderId}) => providers
  ..invalidate(orderPutAwayProvider((workspaceId: workspaceId, orderId: orderId)))
  ..invalidate(stockDocumentGoodsWalkProvider((workspaceId: workspaceId, kind: 'order', id: orderId)));

/// Each delivery of [order]: its lines with what is put away and what is still to put away, and, with [onPutAway], the
/// button for what remains. Nothing is said or offered on a read that failed: the failure stands there with "Try again".
class DeliveryPutAwayProgress extends ConsumerWidget {
  const DeliveryPutAwayProgress({required this.workspaceId, required this.order, required this.keyName, this.onPutAway, super.key});

  final String workspaceId;
  final PurchaseOrder order;

  /// What the keys of the lines, the button and the failure start with.
  final String keyName;

  /// Opens the put-away of what remains of a delivery; null: nothing is offered.
  final void Function(PurchaseOrderReceipt delivery, List<DeliveredLineProgress> lines)? onPutAway;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receipts = ref.watch(purchaseOrderReceiptsProvider(workspaceId));
    final putAway = ref.watch(orderPutAwayProvider((workspaceId: workspaceId, orderId: order.id)));
    if (receipts.error ?? putAway.error case final error?) {
      return StockReadFailed(
        keyName: keyName,
        error: error,
        onRetry: () {
          ref.invalidate(purchaseOrderReceiptsProvider(workspaceId));
          readPutAwayAgain(ProviderScope.containerOf(context, listen: false), workspaceId: workspaceId, orderId: order.id);
        },
      );
    }
    final deliveries = receipts.value;
    final allocations = putAway.value;
    if (deliveries == null || allocations == null) return const LinearProgressIndicator();
    // while either is read again, what stands here may be from before the last delivery: no button until it is not
    final settled = !receipts.isLoading && !putAway.isLoading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final delivery in deliveries)
          if (delivery.orderId == order.id) ..._delivery(context, delivery, allocations, settled: settled),
      ],
    );
  }

  /// The lines of one [delivery] and, once the reads are [settled], the button for what remains of it.
  List<Widget> _delivery(
    BuildContext context,
    PurchaseOrderReceipt delivery,
    List<ReceiptAllocation> allocations, {
    required bool settled,
  }) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final lines = progressOfDelivery(order, delivery, allocations);
    final open = onPutAway;
    return [
      for (final p in lines)
        Text(
          l10n.stockPutAwayProgress(p.description, format.shownQuantity(p.putAway), format.shownQuantity(p.remaining)),
          key: ValueKey('$keyName-${order.reference}-${delivery.id}-${p.lineNo}'),
        ),
      if (open != null && settled && lines.any((p) => p.remaining > ExactQuantity.zero))
        TextButton.icon(
          key: ValueKey('$keyName-${order.reference}-${delivery.id}'),
          onPressed: () => open(delivery, lines),
          icon: const Icon(Icons.move_to_inbox_outlined),
          label: Text(l10n.stockPutAwayRemaining),
        ),
    ];
  }
}

/// "Check", in a form whose put-away may be saved: the order read again, with what is put away of each delivery.
class PutAwayOutcomeCheck extends StatelessWidget {
  const PutAwayOutcomeCheck({required this.workspaceId, required this.order, super.key});

  final String workspaceId;

  /// The order as the form was opened on.
  final PurchaseOrder order;

  @override
  Widget build(BuildContext context) => DeliveryOutcomeCheck(
    keyName: 'putaway-check',
    workspaceId: workspaceId,
    order: order,
    readAgain: () =>
        readPutAwayAgain(ProviderScope.containerOf(context, listen: false), workspaceId: workspaceId, orderId: order.id),
    more: (order) => DeliveryPutAwayProgress(workspaceId: workspaceId, order: order, keyName: 'putaway-check'),
  );
}
