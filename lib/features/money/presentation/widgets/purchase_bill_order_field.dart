// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the order a supplier bill charges, picked in the bill dialog
// while the purchase orders are on: the space's orders that were sent
// (sent, partly or wholly received) to the bill's supplier, or to any
// supplier before one is chosen. Picking one hands it to the dialog, which
// takes its amounts; the server links the bill (0684).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/purchase_order.dart';
import '../../providers/purchase_order_providers.dart';
import 'purchase_labels.dart';

/// Whether a bill may charge [order]: it was sent, and it was not cancelled.
bool billMayCharge(PurchaseOrder order) => order.state != PurchaseOrderState.draft && order.state != PurchaseOrderState.cancelled;

/// The order a bill charges, picked among those of its supplier.
class PurchaseBillOrderField extends ConsumerWidget {
  const PurchaseBillOrderField({
    required this.workspaceId,
    required this.supplierId,
    required this.orderId,
    required this.onChanged,
    super.key,
  });

  final String workspaceId;
  final String? supplierId;
  final String? orderId;

  /// The order picked, or null for none.
  final ValueChanged<PurchaseOrder?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!featureOn(
      ref.watch(enabledFeatureKeysProvider),
      purchaseOrdersKey,
      byDefault: false,
    )) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final orders = [
      for (final o
          in ref.watch(purchaseOrdersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
              const <PurchaseOrder>[])
        if (billMayCharge(o) && (supplierId == null || o.supplierId == supplierId))
          o,
    ];
    if (orders.isEmpty) return const SizedBox.shrink();
    return AppDropdownField<String?>(
      key: const ValueKey('purchase-order-link'),
      label: l10n.purchaseBillOrder,
      // #3782 — a helper line wraps; it is never cut.
      helper: l10n.purchaseBillOrderHint,
      value: orders.any((o) => o.id == orderId) ? orderId : null,
      items: [(null, l10n.purchaseBillNoOrder), for (final o in orders) (o.id, '${purchaseOrderNumberText(l10n, o)} · ${o.supplierName}')],
      onChanged: (id) => onChanged(orders.where((o) => o.id == id).firstOrNull),
    );
  }
}
