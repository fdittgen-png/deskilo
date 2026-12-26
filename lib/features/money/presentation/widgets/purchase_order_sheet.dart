// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the purchase order form, opened from the orders screen.
// #3608 — it is a long task: an order with its lines does not fit a side
// panel, so it opens as a page of its own with an address
// (`/money/purchase-orders/new`, `/money/purchase-orders/<id>/edit`), the
// form in its column and the order's totals beside it
// (purchase_order_page.dart). The fields and their checks are the form's
// (purchase_order_form.dart).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';

/// Opens the purchase order form.
class PurchaseOrderSheet {
  const PurchaseOrderSheet(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  /// The address of the page that edits [orderId], or starts a new order, to [supplierId] and for [projectId] when they are
  /// named.
  static String addressOf(String? orderId, {String? supplierId, String? projectId}) => orderId == null
      ? Routes.purchaseOrderNewFor(supplierId, projectId: projectId)
      : '/money/purchase-orders/${Uri.encodeComponent(orderId)}/edit';

  /// Opens the form for a new order, with [supplierId] and [projectId] chosen when they are named, or for the draft
  /// [orderId]. True once the server has it.
  Future<bool> open({required String workspaceId, String? orderId, String? supplierId, String? projectId}) async =>
      await showLongTask<bool>(context, address: addressOf(orderId, supplierId: supplierId, projectId: projectId)) ?? false;
}
