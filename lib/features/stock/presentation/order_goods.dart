// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is in stock of an order's lines, for the table on its page: the quantities put away, each opening its movement,
// that nothing is, a failed read said as one, and the put-away of what remains of each delivery.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/kit/choice_menu.dart';
import '../../money/domain/purchase_order.dart';
import '../../money/domain/purchase_order_receipt.dart';
import '../../money/presentation/purchase_order_stock_seam.dart';
import '../../money/presentation/widgets/purchase_labels.dart' show purchaseQuantityInUnit;
import '../../money/providers/purchase_order_providers.dart';
import '../domain/put_away_progress.dart';
import '../domain/stock_page.dart' show StockItem;
import '../domain/stock_receiving.dart';
import '../providers/stock_providers.dart';
import 'put_away_outcome.dart';
import 'stock_read_failed.dart';

/// Opens the put-away of what remains of a delivery.
typedef OpenPutAway = void Function(PurchaseOrderReceipt delivery, List<DeliveredLineProgress> lines);

/// Reads what is in stock of [order]. Nothing is said or offered on a read that failed: the failure stands there with
/// "Try again". With [onPutAway], each delivery with goods still to put away has its button.
OrderGoods readOrderGoods(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required PurchaseOrder order,
  OpenPutAway? onPutAway,
}) {
  final receipts = ref.watch(purchaseOrderReceiptsProvider(workspaceId));
  final putAway = ref.watch(orderPutAwayProvider((workspaceId: workspaceId, orderId: order.id)));
  if (receipts.error ?? putAway.error case final error?) {
    return OrderGoods(
      below: [
        StockReadFailed(
          keyName: 'purchase-order-putaway',
          error: error,
          onRetry: () {
            ref.invalidate(purchaseOrderReceiptsProvider(workspaceId));
            readPutAwayAgain(ProviderScope.containerOf(context, listen: false), workspaceId: workspaceId, orderId: order.id);
          },
        ),
      ],
    );
  }
  final deliveries = receipts.value;
  final allocations = putAway.value;
  if (deliveries == null || allocations == null) return const OrderGoods(below: [LinearProgressIndicator()]);
  final units = {
    for (final item in ref.watch(stockItemsProvider(workspaceId)).settled ?? const <StockItem>[]) item.id: item.unit, // empty-ok: the quantity in the order's unit stands alone
  };
  final byLine = <int, List<ReceiptAllocation>>{};
  for (final a in allocations) {
    (byLine[a.lineNo] ??= []).add(a);
  }
  // while either is read again, what stands here may be from before the last delivery: no button until it is not
  final settled = !receipts.isLoading && !putAway.isLoading;
  return OrderGoods(
    cells: {
      for (final MapEntry(key: line, value: goods) in byLine.entries)
        line: _GoodsInStock(keyName: 'purchase-order-goods-${order.reference}-$line', goods: goods, units: units),
    },
    below: [
      if (allocations.isEmpty)
        Text(context.l10n.stockOrderNothingInStock, key: ValueKey('purchase-order-goods-none-${order.reference}')),
      if (onPutAway != null && settled) ..._remaining(context, order, deliveries, allocations, onPutAway),
    ],
  );
}

/// A button for each delivery of [order] with goods of the stock still to put away, naming the day it arrived.
List<Widget> _remaining(
  BuildContext context,
  PurchaseOrder order,
  List<PurchaseOrderReceipt> deliveries,
  List<ReceiptAllocation> allocations,
  OpenPutAway onPutAway,
) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final open = [
    for (final d in deliveries)
      if (d.orderId == order.id)
        if (progressOfDelivery(order, d, allocations) case final lines
            // goods of no stock item have no place: they never remain to be put away
            when lines.any((p) => p.serviceId != null && p.remaining > ExactQuantity.zero))
          (delivery: d, lines: lines),
  ];
  return [
    for (final (:delivery, :lines) in open)
      TextButton.icon(
        key: ValueKey('purchase-order-putaway-${order.reference}-${delivery.id}'),
        onPressed: () => onPutAway(delivery, lines),
        icon: const Icon(Icons.move_to_inbox_outlined),
        label: Text(l10n.stockPutAwayRemainingOf(format.calendarDay(delivery.receivedOn))),
      ),
  ];
}

/// Lets the reader choose one of [movements], each named by the quantity it put away; null when none was chosen.
@visibleForTesting
Future<String?> chooseGoodsMovement(BuildContext context, Map<String, String> movements) => showChoiceMenu<String>(context, [
  for (final MapEntry(key: id, value: quantity) in movements.entries)
    MenuChoice(key: ValueKey('purchase-order-goods-$id'), label: quantity, value: id),
]);

/// The [goods] of one line in stock, each unit they were put away in once. Pressed, it opens their movement, or lets the
/// reader choose one when they were put away in several goes.
class _GoodsInStock extends StatelessWidget {
  const _GoodsInStock({required this.keyName, required this.goods, required this.units});

  final String keyName;
  final List<ReceiptAllocation> goods;

  /// The unit the stock keeps each item in, by the item.
  final Map<String, String> units;

  /// The quantity of [some] of the goods, all put away in one unit of one item: in the unit of the order and, only when
  /// the stock keeps it in another, in that one in brackets.
  String _text(BuildContext context, List<ReceiptAllocation> some) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    ExactQuantity sum(ExactQuantity Function(ReceiptAllocation a) of) =>
        some.fold(ExactQuantity.zero, (total, a) => total + of(a));
    final entered = purchaseQuantityInUnit(l10n, format, sum((a) => a.enteredQuantity), some.first.enteredUnit);
    final unit = units[some.first.itemId];
    if (unit == null || unit == some.first.enteredUnit) return entered;
    return l10n.stockInStockAs(entered, purchaseQuantityInUnit(l10n, format, sum((a) => a.inventoryQuantity), unit));
  }

  /// Opens the movement of the goods, asking which when there are several.
  Future<void> _open(BuildContext context) async {
    final movement = goods.length == 1
        ? goods.single.movementId
        : await chooseGoodsMovement(context, {for (final a in goods) a.movementId: _text(context, [a])});
    if (movement != null && context.mounted) unawaited(context.push(Routes.stockMovement(movement)));
  }

  @override
  Widget build(BuildContext context) {
    final groups = <(String, String), List<ReceiptAllocation>>{};
    for (final a in goods) {
      (groups[(a.itemId, a.enteredUnit)] ??= []).add(a);
    }
    return TextButton(
      key: ValueKey(keyName),
      style: TextButton.styleFrom(padding: EdgeInsets.zero),
      onPressed: () => _open(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [for (final some in groups.values) Text(_text(context, some), textAlign: TextAlign.end)],
      ),
    );
  }
}
