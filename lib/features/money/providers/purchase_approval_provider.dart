// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/read_to_end.dart';
import '../data/supabase_purchase_approval_reads.dart';
import '../data/supabase_purchase_decision_reads.dart';
import '../domain/own_decision.dart';
import '../domain/purchase_approval_reads.dart';
import 'credit_providers.dart';
import 'recorded_purchases.dart';
import 'supplier_providers.dart' show shownWithSuppliers;

export 'credit_providers.dart' show purchaseApprovalAccessPendingProvider, purchaseApprovalAccessProvider;

final purchaseApprovalReadsProvider = Provider<PurchaseApprovalReads>(
  (ref) => SupabasePurchaseApprovalReads(ref.watch(moneyClientProvider)),
);

/// What a read of the approvals of [workspaceId] answers instead of asking the
/// server; null when the person may read them.
///
/// While the business or the membership is still loading, an answer that stays
/// open: the read is built again as soon as they are known. A person without
/// the right is refused with an error.
Future<T>? _insteadOfReading<T>(Ref ref, String workspaceId) {
  if (ref.watch(purchaseApprovalAccessProvider(workspaceId))) return null;
  if (ref.watch(purchaseApprovalAccessPendingProvider)) return Completer<T>().future;
  throw StateError('purchase approvals are not available');
}

/// The first page supplies the badge count; errors are never converted to zero.
final purchaseApprovalPageProvider = FutureProvider.autoDispose
    .family<
      PurchaseApprovalPage,
      ({String workspaceId, PurchaseApprovalCursor? after})
    >((ref, key) {
      return _insteadOfReading<PurchaseApprovalPage>(ref, key.workspaceId) ??
          ref.watch(purchaseApprovalReadsProvider).page(key.workspaceId, after: key.after);
    }, name: 'purchaseApprovalPageProvider');

/// One document waiting for a decision, as the pages show it: its supplier is invented while the app is filmed.
/// Read after the list that names it, so it is held until then.
final purchaseApprovalDetailProvider = FutureProvider.autoDispose
    .family<PurchaseApprovalDetail, ({String workspaceId, String purchaseId})>((
      ref,
      key,
    ) => readToEnd(ref, () async {
      final instead = _insteadOfReading<PurchaseApprovalDetail>(ref, key.workspaceId);
      if (instead != null) return instead;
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
    }), name: 'purchaseApprovalDetailProvider');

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
