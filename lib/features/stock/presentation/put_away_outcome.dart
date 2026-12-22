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
import '../../money/presentation/widgets/purchase_labels.dart' show purchaseQuantityInUnit;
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

/// Each delivery of [order]: its lines with what is put away and what is still to put away. Nothing is said on a read that
/// failed: the failure stands there with "Try again".
class _DeliveryPutAwayProgress extends ConsumerWidget {
  const _DeliveryPutAwayProgress({required this.workspaceId, required this.order, required this.keyName});

  final String workspaceId;
  final PurchaseOrder order;

  /// What the keys of the lines and the failure start with.
  final String keyName;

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final delivery in deliveries)
          if (delivery.orderId == order.id) ..._delivery(context, delivery, allocations),
      ],
    );
  }

  /// The lines of one [delivery].
  List<Widget> _delivery(BuildContext context, PurchaseOrderReceipt delivery, List<ReceiptAllocation> allocations) {
    final l10n = context.l10n;
    String shown(ExactQuantity quantity, String unit) => purchaseQuantityInUnit(l10n, appFormatOf(context), quantity, unit);
    return [
      for (final p in progressOfDelivery(order, delivery, allocations))
        Text(
          l10n.stockPutAwayProgress(p.description, shown(p.putAway, p.unit), shown(p.remaining, p.unit)),
          key: ValueKey('$keyName-${order.reference}-${delivery.id}-${p.lineNo}'),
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
    more: (order) => _DeliveryPutAwayProgress(workspaceId: workspaceId, order: order, keyName: 'putaway-check'),
  );
}
