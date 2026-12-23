// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_purchase_approval_reads.dart';
import '../data/supabase_purchase_decision_reads.dart';
import '../domain/own_decision.dart';
import '../domain/purchase_approval_reads.dart';
import 'credit_providers.dart';
import 'recorded_purchases.dart';
import 'supplier_providers.dart' show shownWithSuppliers;

export 'credit_providers.dart' show purchaseApprovalAccessProvider;

final purchaseApprovalReadsProvider = Provider<PurchaseApprovalReads>(
  (ref) => SupabasePurchaseApprovalReads(ref.watch(moneyClientProvider)),
);

/// The first page supplies the badge count; errors are never converted to zero.
final purchaseApprovalPageProvider = FutureProvider.autoDispose
    .family<
      PurchaseApprovalPage,
      ({String workspaceId, PurchaseApprovalCursor? after})
    >((ref, key) {
      if (!ref.watch(purchaseApprovalAccessProvider(key.workspaceId))) {
        throw StateError('purchase approvals are not available');
      }
      return ref
          .watch(purchaseApprovalReadsProvider)
          .page(key.workspaceId, after: key.after);
    }, name: 'purchaseApprovalPageProvider');

/// One document waiting for a decision, as the pages show it: its supplier is invented while the app is filmed.
final purchaseApprovalDetailProvider = FutureProvider.autoDispose
    .family<PurchaseApprovalDetail, ({String workspaceId, String purchaseId})>((
      ref,
      key,
    ) async {
      if (!ref.watch(purchaseApprovalAccessProvider(key.workspaceId))) {
        throw StateError('purchase approvals are not available');
      }
      final pendingPage = ref.watch(
        purchaseApprovalPageProvider((
          workspaceId: key.workspaceId,
          after: null,
        )).future,
      );
      final reads = ref.watch(purchaseApprovalReadsProvider);
      await pendingPage;
      return shownWithSuppliers(
        ref,
        key.workspaceId,
        reads.detail(key.workspaceId, key.purchaseId),
        (sent, keys) => PurchaseApprovalDetail(
          detail: recordingPurchaseDetail(sent.detail, keys),
          canApprove: sent.canApprove,
          canReject: sent.canReject,
          fx: sent.fx,
        ),
      );
    }, name: 'purchaseApprovalDetailProvider');

/// Where the decision on a purchase document is read.
final purchaseDecisionReadsProvider = Provider<PurchaseDecisionReads>(
  (ref) => SupabasePurchaseDecisionReads(ref.watch(moneyClientProvider)),
);

/// What the signed-in person can do now with one purchase document, and for whom it waits.
final purchaseDecisionProvider = FutureProvider.autoDispose
    .family<PurchaseDecisionState, ({String workspaceId, String purchaseId})>(
      (ref, key) => ref.watch(purchaseDecisionReadsProvider).decision(key.workspaceId, key.purchaseId),
      name: 'purchaseDecisionProvider',
    );
