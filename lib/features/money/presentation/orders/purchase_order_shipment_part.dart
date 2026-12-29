// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the linked supplier of a purchase order says it ships, on the page of the order: its days beside the day wanted,
// and its deliveries with what is in them and how to follow them. Nothing of it is a receipt, and the page says so.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/copy_value.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/counterpart.dart';
import '../../domain/order_line_variant.dart';
import '../../domain/purchase_order.dart';
import '../../providers/counterpart_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/purchase_labels.dart';

/// The day [order] is wanted and the days its supplier says it ships, the order's and those of the lines that differ
/// from it. Nothing while the supplier said no day.
class PurchaseOrderSellerDays extends StatelessWidget {
  const PurchaseOrderSellerDays({required this.order, super.key});

  final PurchaseOrder order;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dates = appFormatOf(context).dates(DateShape.date);
    final apart = [
      for (final l in order.lines)
        if (l.sellerShipsOn case final day? when day != order.sellerShipsOn) (line: l, day: day),
    ];
    if (order.sellerShipsOn == null && apart.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (order.expectedOn case final day?)
          Text(l10n.orderWantedBy(dates.format(day)), key: const ValueKey('purchase-order-wanted')),
        if (order.sellerShipsOn case final day?)
          Text(
            l10n.purchaseOrderSellerShips(order.supplierName, dates.format(day)),
            key: const ValueKey('purchase-order-seller-ships'),
          ),
        for (final a in apart)
          Text(
            l10n.purchaseOrderSellerShipsLine(a.line.text, dates.format(a.day)),
            key: ValueKey('purchase-order-seller-ships-${a.line.lineNo}'),
          ),
      ],
    );
  }
}

/// The deliveries the linked supplier of [order] sent. Nothing where the order is not shared, nothing was sent, or the
/// person does not write purchases.
class PurchaseOrderOnItsWay extends ConsumerWidget {
  const PurchaseOrderOnItsWay({required this.order, required this.workspaceId, super.key});

  final PurchaseOrder order;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!MoneyViewData.gates(ref).linkedOrdersOn ||
        !MoneyViewData.purchasePermissionNames(ref).contains('managePurchases')) {
      return const SizedBox.shrink();
    }
    // a shipment that cannot be read is none here: the order is received as ever
    final rows = ref.watch(counterpartsProvider(workspaceId)).settled;
    final shipment = counterpartOf(rows, CounterpartKind.purchaseOrder, order.id)?.shipment;
    if (shipment == null || shipment.deliveries.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final filmed = ref.watch(recordingPrivacyProvider);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('purchase-order-on-its-way'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Row(
              children: [
                Expanded(child: KitLabel(shipment.onTheWay ? l10n.purchaseOrderOnItsWay : l10n.purchaseOrderSent)),
                HelpDot(l10n.purchaseOrderOnItsWay, anchor: MoneyHelpAnchor.moneyOrdersShipment),
              ],
            ),
            Text(l10n.purchaseOrderOnItsWayHint(order.supplierName)),
            for (final d in shipment.deliveries) _SentDeliveryView(delivery: d, order: order, variants: shipment.variants, filmed: filmed),
          ],
        ),
      ),
    );
  }
}

/// One delivery: its day, how much of which line, what went back, and how to follow it.
class _SentDeliveryView extends StatelessWidget {
  const _SentDeliveryView({required this.delivery, required this.order, required this.variants, required this.filmed});

  final SentDelivery delivery;
  final PurchaseOrder order;

  /// The variants the seller sends, for a line that leaves its own open.
  final Map<int, String> variants;

  /// Whether the app is being filmed: the tracking code, which leads to an address, is then a reference.
  final bool filmed;

  /// The words of [line]; where it names no variant, with the one that is sent.
  String _named(PurchaseOrderLine line) => line.variant.isEmpty ? withVariantName(line.text, variants[line.lineNo] ?? '') : line.text;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final lines = {for (final l in order.lines) l.lineNo: l};
    final code = filmed ? recordingReference(delivery.trackingCode) : delivery.trackingCode;
    return Column(
      key: ValueKey('purchase-order-sent-delivery-${delivery.number}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.purchaseOrderSentDelivery(
            '${delivery.number}',
            switch (delivery.deliveredOn) {
              final day? => format.dates(DateShape.date).format(day),
              null => l10n.purchaseOrderNoDay,
            },
          ),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final sent in delivery.lines)
          // a line the page has not read yet comes with the next reading of the order
          if (lines[sent.lineNo] case final line?) ...[
            Text(l10n.labelWithValue(_named(line), purchaseQuantityInUnit(l10n, format, sent.quantity, line.unit))),
            if (!delivery.takenBack && !sent.takenBack.isZero)
              Text(l10n.purchaseOrderSentBack(purchaseQuantityInUnit(l10n, format, sent.takenBack, line.unit))),
          ],
        if (delivery.takenBack) Text(l10n.purchaseOrderSentAllBack),
        if (delivery.leftOut > 0) Text(l10n.purchaseOrderSentLeftOut(delivery.leftOut)),
        if (delivery.carrier.isNotEmpty) Text(l10n.deliveryCarrierLine(delivery.carrier)),
        if (code.isNotEmpty)
          Row(
            children: [
              Flexible(child: Text(l10n.labelWithValue(l10n.deliveryTrackingField, code))),
              CopyValueButton(value: code),
            ],
          ),
      ],
    );
  }
}
