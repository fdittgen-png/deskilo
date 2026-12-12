// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the purchase orders: their repository (overridable in tests and
// the demonstration) and the space's list.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/purchase_bill_match.dart';
import '../data/supabase_purchase_order_repository.dart';
import '../domain/purchase_match.dart';
import '../domain/purchase_order.dart';
import '../domain/purchase_order_receipt.dart';
import 'credit_providers.dart';

final purchaseOrderRepositoryProvider = Provider<PurchaseOrderRepository>(
  (ref) => SupabasePurchaseOrderRepository(ref.watch(moneyClientProvider)),
);

/// The space's purchase orders, the latest first.
final purchaseOrdersProvider = FutureProvider.autoDispose
    .family<List<PurchaseOrder>, String>(
      (ref, workspaceId) =>
          ref.watch(purchaseOrderRepositoryProvider).fetchOrders(workspaceId),
    );

/// #3307 — the space's e-mail attempts, the latest first.
final purchaseOrderSendsProvider = FutureProvider.autoDispose
    .family<List<PurchaseOrderSend>, String>(
      (ref, workspaceId) =>
          ref.watch(purchaseOrderRepositoryProvider).fetchSends(workspaceId),
    );

/// #3307 — how the space e-mails its orders; null before it is configured.
final purchaseOrderMailSettingsProvider = FutureProvider.autoDispose
    .family<PurchaseOrderMailSettings?, String>(
      (ref, workspaceId) => ref
          .watch(purchaseOrderRepositoryProvider)
          .fetchMailSettings(workspaceId),
    );

/// #3307 — the space's deliveries, the latest first.
final purchaseOrderReceiptsProvider = FutureProvider.autoDispose
    .family<List<PurchaseOrderReceipt>, String>(
      (ref, workspaceId) =>
          ref.watch(purchaseOrderRepositoryProvider).fetchReceipts(workspaceId),
    );

/// #4964 -- how a quantity in one unit reads in another: the business's defined conversions, wired by the
/// composition root from the stock (money never imports it); null without it, when only equal units compare.
final purchaseUnitStepProvider = FutureProvider.autoDispose.family<UnitStep?, String>((ref, workspaceId) async => null);

/// #4964 -- an order with its deliveries and the bills charging it: what a bill being entered is compared with.
final orderBillsProvider = FutureProvider.autoDispose.family<OrderBills?, ({String workspaceId, String orderId})>(
  (ref, key) => ref.watch(purchaseOrderRepositoryProvider).fetchOrderBills(key.workspaceId, key.orderId),
);

/// #4964 -- a supplier bill compared with the order it charges, line by line.
final billMatchProvider = FutureProvider.autoDispose
    .family<BillMatchView, ({String workspaceId, String purchaseId, String currency})>(
      (ref, key) async => readBillMatch(
        ref.watch(purchaseOrderRepositoryProvider),
        workspaceId: key.workspaceId,
        billId: key.purchaseId,
        currency: key.currency,
        unitStep: await ref.watch(purchaseUnitStepProvider(key.workspaceId).future),
      ),
    );

/// #4964 -- the bill's comparison read again, now, past any cached read: what an approval checks against what the
/// person saw (two approvals of bills against the same goods).
final billMatchNowProvider = Provider<Future<BillMatchView> Function(({String workspaceId, String purchaseId, String currency}) key, UnitStep? step)>(
  (ref) => (key, step) => readBillMatch(
    ref.read(purchaseOrderRepositoryProvider),
    workspaceId: key.workspaceId,
    billId: key.purchaseId,
    currency: key.currency,
    unitStep: step,
  ),
);
