// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_purchase_decision_reads.dart';
import '../domain/own_decision.dart';
import 'credit_providers.dart';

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
