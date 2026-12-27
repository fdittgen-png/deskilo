// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the purchase orders: their repository (overridable in tests and
// the demonstration) and the space's list.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../application/purchase_bill_match.dart';
import '../data/supabase_purchase_order_repository.dart';
import '../domain/purchase_match.dart';
import '../domain/purchase_order.dart';
import '../domain/purchase_order_receipt.dart';
import 'credit_providers.dart';
import 'recorded_purchases.dart';
import 'supplier_providers.dart' show recordedSupplierKeysProvider, shownWithSuppliers;

final purchaseOrderRepositoryProvider = Provider<PurchaseOrderRepository>(
  (ref) => SupabasePurchaseOrderRepository(ref.watch(moneyClientProvider)),
);

/// The space's purchase orders, the latest first, as the pages show them: their suppliers are invented while the app is
/// filmed.
final purchaseOrdersProvider = FutureProvider.autoDispose
    .family<List<PurchaseOrder>, String>(
      (ref, workspaceId) => shownWithSuppliers(
        ref,
        workspaceId,
        ref.watch(purchaseOrderRepositoryProvider).fetchOrders(workspaceId),
        (orders, keys) => [for (final o in orders) recordingPurchaseOrder(o, keys)],
      ),
      name: 'purchaseOrdersProvider',
    );

/// The purchase orders as the server sent them, for what is no page: a printed order and its mail carry the true
/// supplier while the app is being filmed too.
final purchaseOrdersAsSentProvider = FutureProvider.autoDispose.family<List<PurchaseOrder>, String>((ref, workspaceId) {
  // not filming, the pages hold the server's own words: nothing is read twice; filming, the true orders are read again
  // with those of the page
  final read = ref.watch(purchaseOrdersProvider(workspaceId).future);
  if (!ref.watch(recordingPrivacyProvider)) return read;
  read.ignore();
  return ref.watch(purchaseOrderRepositoryProvider).fetchOrders(workspaceId);
}, name: 'purchaseOrdersAsSentProvider');

/// #3307 — the space's e-mail attempts, the latest first, as the pages show them: while the app is filmed each names
/// the invented address of its order.
final purchaseOrderSendsProvider = FutureProvider.autoDispose
    .family<List<PurchaseOrderSend>, String>(
      (ref, workspaceId) async {
        final sends = ref.watch(purchaseOrderRepositoryProvider).fetchSends(workspaceId);
        if (!ref.watch(recordingPrivacyProvider)) return sends;
        // an attempt names its order only; the order names the supplier
        final orders = ref.watch(purchaseOrdersProvider(workspaceId).future);
        final suppliers = orders.then(
          (all) => {for (final o in all) o.id: o.supplierId},
          // orders that cannot be read leave each attempt under its own key: the address is invented all the same
          onError: (Object e, StackTrace st) {
            TraceLogger.instance.warn('money', 'the orders behind the e-mails were not read', error: e, stackTrace: st);
            return const <String, String>{};
          },
        );
        final keys = ref.watch(recordedSupplierKeysProvider(workspaceId).future);
        final shown = await sends;
        final (of, by) = (await suppliers, await keys);
        return [for (final s in shown) recordingPurchaseOrderSend(s, of, by)];
      },
      name: 'purchaseOrderSendsProvider',
    );

/// #3307 — how the space e-mails its orders; null before it is configured.
final purchaseOrderMailSettingsProvider = FutureProvider.autoDispose
    .family<PurchaseOrderMailSettings?, String>(
      (ref, workspaceId) => ref
          .watch(purchaseOrderRepositoryProvider)
          .fetchMailSettings(workspaceId),
      name: 'purchaseOrderMailSettingsProvider',
    );

/// #3307 — the space's deliveries, the latest first.
final purchaseOrderReceiptsProvider = FutureProvider.autoDispose
    .family<List<PurchaseOrderReceipt>, String>(
      (ref, workspaceId) =>
          ref.watch(purchaseOrderRepositoryProvider).fetchReceipts(workspaceId),
      name: 'purchaseOrderReceiptsProvider',
    );

/// #4964 -- how a quantity in one unit reads in another: the business's defined conversions, wired by the
/// composition root from the stock (money never imports it); null without it, when only equal units compare.
final purchaseUnitStepProvider = FutureProvider.autoDispose.family<UnitStep?, String>((ref, workspaceId) async => null, name: 'purchaseUnitStepProvider');

/// #4964 -- an order with its deliveries and the bills charging it: what a bill being entered is compared with.
final orderBillsProvider = FutureProvider.autoDispose.family<OrderBills?, ({String workspaceId, String orderId})>(
  (ref, key) => ref.watch(purchaseOrderRepositoryProvider).fetchOrderBills(key.workspaceId, key.orderId),
  name: 'orderBillsProvider',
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
      name: 'billMatchProvider',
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
