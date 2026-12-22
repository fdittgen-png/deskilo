// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier bill starts at once its order is picked and goods of it were accepted.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/trace/trace_logger.dart';
import '../../domain/purchase_match.dart';
import '../../domain/purchase_order.dart';
import '../../providers/purchase_order_providers.dart';

/// What a bill against [order] starts at: the order's total while nothing was accepted, else what its accepted goods
/// leave to charge once its earlier bills are counted. Null when those bills could not be read: the person then enters
/// the amounts from the paper, since the order's total would be a figure nobody owes.
Future<BillAmounts?> readBillStart(WidgetRef ref, String workspaceId, PurchaseOrder order) async {
  final total = (grossCents: order.totalCents, taxCents: order.vatCents);
  if (order.lines.every((l) => l.receivedQuantity.isZero)) return total;
  try {
    final bills = ref.read(orderBillsProvider((workspaceId: workspaceId, orderId: order.id)).future);
    final step = ref.read(purchaseUnitStepProvider(workspaceId).future);
    final of = await bills;
    return of == null ? null : billStartOf(of, unitStep: await step);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'what the accepted goods leave to charge was not read', error: e, stackTrace: st);
    return null;
  }
}
