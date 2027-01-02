// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is left to deliver, as a view of the order list: one row per line of an order with something left, the earliest day
// wanted first, and the way to the order. Beside it the chip that says how much of an order's goods left.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show DocumentNumber;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/record_card_parts.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import '../quotes/quote_text.dart';
import '../widgets/purchase_labels.dart';
import 'order_text.dart';
import 'partial_delivery_field.dart';

/// How much of an order's goods left, as a chip; null for an order that delivers none, or none yet. A state this app does
/// not know is named by the server's own word.
StatusChip? orderDeliveryChip(AppLocalizations l10n, OrderDelivery? delivery) =>
    deliveryStateChip(l10n, delivery?.state, word: delivery?.stateWord);

/// The chip of a delivery [state], which the server calls [word]; as [orderDeliveryChip].
StatusChip? deliveryStateChip(AppLocalizations l10n, OrderDeliveryState? state, {String? word}) => switch (state) {
  OrderDeliveryState.partial => StatusChip(label: l10n.orderDeliveryPartial, tone: StatusTone.warn),
  OrderDeliveryState.complete => StatusChip(label: l10n.orderDeliveryComplete, tone: StatusTone.ok),
  OrderDeliveryState.unknown => StatusChip(
    label: l10n.orderDeliveryUnknown(word ?? ''),
    tone: StatusTone.neutral,
  ),
  OrderDeliveryState.none || null => null,
};

/// The lines still to deliver of the business's orders.
class OrderBacklogView extends ConsumerWidget {
  const OrderBacklogView({super.key, required this.workspaceId, required this.names});

  final String workspaceId;

  /// The customers' names by subject.
  final Map<String, String> names;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final backlog = ref.watch(orderBacklogProvider(workspaceId));
    if (backlog case AsyncError(:final error)) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: ReadFailureBanner(
          error: error,
          refusal: error is OrderRefusal ? orderRefusalText(l10n, error) : null,
          retryKey: const ValueKey('orders-backlog-retry'),
          onRetry: () => ref.invalidate(orderBacklogProvider(workspaceId)),
        ),
      );
    }
    String customer(OrderBacklogLine b) => names[b.subjectId] ?? '';
    return RecordsTable<OrderBacklogLine>(
      tableId: 'order-backlog',
      rows: backlog.value ?? const [], // empty-ok: the table shows loading while it is not read
      state: backlog.hasValue ? RecordsState.ready : RecordsState.loading,
      keyOf: (b) => '${b.orderId}/${b.line.lineId}',
      searchText: (b) => '${b.reference} ${customer(b)} ${b.description}',
      onOpen: (b) => openRecord(context, Routes.moneyOrders, b.orderId),
      empty: EmptyState(
        key: const ValueKey('orders-backlog-empty'),
        icon: Icons.local_shipping_outlined,
        title: l10n.ordersRemainingEmpty,
      ),
      columns: _columns(context, l10n, customer),
      cardBuilder: (context, b) => ListTile(
        key: ValueKey('orders-backlog-${b.orderId}-${b.line.lineId}'),
        title: Text(b.description),
        subtitle: RecordCardLine([
          CardPart.figure(b.reference),
          if (customer(b).isNotEmpty) CardPart.words(customer(b)),
          if (b.requestedOn case final day?) CardPart.figure(l10n.orderWantedBy(quoteDate(context, day))),
          if (!b.line.partial.allowed) CardPart.words(l10n.goodsLineWhole(partialDeliverySourceText(l10n, b.line.partial))),
        ]),
        trailing: RecordCardEnd(children: [Text(_left(context, b))]),
      ),
    );
  }

  /// What is left of what was ordered, with the line's unit.
  String _left(BuildContext context, OrderBacklogLine b) {
    final (l10n, format) = (context.l10n, appFormatOf(context));
    return l10n.ordersRemainingOf(format.quantity(b.line.left), purchaseQuantityInUnit(l10n, format, b.line.ordered, b.unitLabel));
  }

  List<RecordColumn<OrderBacklogLine>> _columns(
    BuildContext context,
    AppLocalizations l10n,
    String Function(OrderBacklogLine) customer,
  ) => [
    RecordColumn(
      id: 'number',
      label: l10n.invoiceRegisterNumber,
      kind: RecordColumnKind.documentNumber,
      flex: 2,
      hideable: false,
      sortKey: (b) => DocumentNumber(b.reference),
      cell: (_, b) => Text(b.reference),
    ),
    RecordColumn(
      id: 'customer',
      label: l10n.invoicingColCustomer,
      rank: 0,
      flex: 4,
      sortKey: (b) => customer(b),
      cell: (_, b) => Text(customer(b), overflow: TextOverflow.ellipsis),
    ),
    RecordColumn(
      id: 'line',
      label: l10n.ordersRemainingLine,
      rank: 1,
      flex: 4,
      sortKey: (b) => b.description,
      cell: (_, b) => Text(b.description, overflow: TextOverflow.ellipsis),
    ),
    RecordColumn(
      id: 'left',
      label: l10n.ordersRemainingLeft,
      kind: RecordColumnKind.number,
      rank: 0,
      flex: 3,
      cell: (context, b) => Text(_left(context, b)),
    ),
    RecordColumn(
      id: 'wanted-by',
      label: l10n.orderFieldRequestedOn,
      kind: RecordColumnKind.date,
      rank: 2,
      flex: 3,
      sortKey: (b) => b.requestedOn ?? DateTime(9999),
      cell: (_, b) => Text(b.requestedOn == null ? '' : quoteDate(context, b.requestedOn!)),
    ),
    RecordColumn(
      id: 'parts',
      label: l10n.partialDeliveryField,
      rank: 3,
      staysBeside: false,
      flex: 4,
      sortKey: (b) => b.line.partial.allowed ? 1 : 0,
      cell: (_, b) => Text(
        b.line.partial.allowed
            ? l10n.partialDeliveryAllow
            : l10n.goodsLineWhole(partialDeliverySourceText(l10n, b.line.partial)),
        overflow: TextOverflow.ellipsis,
      ),
    ),
  ];
}
