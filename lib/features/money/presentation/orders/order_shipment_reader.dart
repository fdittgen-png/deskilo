// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who else reads the ship days and deliveries a seller enters: the linked customer the document is shared with. Said
// where they are entered, and only while the server really tells them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/counterpart.dart';
import '../../domain/goods_delivery.dart' show GoodsDeliverySource;
import '../../providers/counterpart_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/billing_party_link_texts.dart' show filmedName;

/// The server that first tells the buyer what the seller ships.
const int _tellsSince = 1442;

/// One sentence that names the linked customer who reads what is entered for the document [documentId] of [kind].
class OrderShipmentReader extends ConsumerWidget {
  const OrderShipmentReader({required this.workspaceId, required this.kind, required this.documentId, super.key});

  /// The sentence above what is entered for a delivery of the quote or order [sourceId]; null for a delivery of an
  /// invoice, which no linked customer is told of.
  static OrderShipmentReader? ofDelivery({
    required String workspaceId,
    required GoodsDeliverySource source,
    required String sourceId,
  }) => switch (source) {
    GoodsDeliverySource.invoice => null,
    GoodsDeliverySource.quote => OrderShipmentReader(
      workspaceId: workspaceId,
      kind: CounterpartKind.quote,
      documentId: sourceId,
    ),
    GoodsDeliverySource.order => OrderShipmentReader(
      workspaceId: workspaceId,
      kind: CounterpartKind.salesOrder,
      documentId: sourceId,
    ),
  };

  final String workspaceId;
  final CounterpartKind kind;
  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tells = (MoneyViewData.serverSchema(ref) ?? 0) >= _tellsSince;
    if (!tells || !MoneyViewData.gates(ref).linkedOrdersOn) return const SizedBox.shrink();
    // shared orders that cannot be read are none here: nothing is claimed of a customer
    final row = counterpartOf(ref.watch(counterpartsProvider(workspaceId)).settled, kind, documentId);
    if (row == null || !sellerShipmentTold(row)) return const SizedBox.shrink();
    return Text(
      context.l10n.orderShipmentReader(filmedName(ref, row.partnerId ?? row.id, row.partner)),
      key: const ValueKey('order-shipment-reader'),
    );
  }
}
