// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where an action on a purchase order starts: the page may show an invented supplier, the action works on the true order.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/purchase_order.dart';
import '../providers/purchase_order_providers.dart';
import '../providers/recorded_purchases.dart';

/// The order behind [shown] as the server sent it, for a document or a mail. Throws [PurchaseOrderNotAsShown] when it
/// is not the one the person sees any more.
Future<PurchaseOrder> sentPurchaseOrder(WidgetRef ref, String workspaceId, PurchaseOrder shown) async {
  final sent = await ref.read(purchaseOrdersAsSentProvider(workspaceId).future);
  final order = sent.where((o) => o.id == shown.id).firstOrNull;
  if (order == null || order.revision != shown.revision) throw PurchaseOrderNotAsShown(shown.id);
  return order;
}
