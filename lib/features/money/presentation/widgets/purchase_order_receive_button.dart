// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Record a delivery" of an order. An order whose goods were here when it was typed opens the form by itself, once.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/purchase_order.dart';
import '../../providers/agreed_articles_provider.dart';
import 'purchase_order_receipt_form.dart';

/// Opens the form that records a delivery of [order].
class PurchaseOrderReceiveButton extends ConsumerStatefulWidget {
  const PurchaseOrderReceiveButton({required this.order, required this.workspaceId, super.key});

  final PurchaseOrder order;
  final String workspaceId;

  @override
  ConsumerState<PurchaseOrderReceiveButton> createState() => _PurchaseOrderReceiveButtonState();
}

class _PurchaseOrderReceiveButtonState extends ConsumerState<PurchaseOrderReceiveButton> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(orderAlreadyHereProvider.notifier).take(widget.order.id)) unawaited(_open());
    });
  }

  /// Opens the form of the delivery.
  Future<void> _open() => PurchaseOrderReceiptForm.show(context, ref, workspaceId: widget.workspaceId, order: widget.order);

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: ValueKey('purchase-order-receive-${widget.order.reference}'),
    onPressed: _open,
    icon: const Icon(Icons.inventory_2_outlined),
    label: Text(context.l10n.purchaseOrderReceive),
  );
}
