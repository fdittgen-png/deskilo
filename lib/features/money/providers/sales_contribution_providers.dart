// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a quote or an order is estimated to earn, for whoever may see costs.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../data/supabase_sales_contribution_reader.dart';
import '../domain/sales_contribution.dart';
import 'credit_providers.dart';
import 'money_workspace_seam.dart';

/// Who answers what a document is estimated to earn.
final salesContributionReaderProvider = Provider<SalesContributionReader>(
  (ref) => SupabaseSalesContributionReader(ref.watch(moneyClientProvider)),
);

/// Whether the person may ask what a document is estimated to earn: the business keeps stock, and they see its finances
/// or buy for it, as stock_sees_cost decides on the server.
final maySeeContributionProvider = Provider.autoDispose<bool>((ref) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement)) return false;
  const either = {WorkspacePermission.viewFinances, WorkspacePermission.managePurchases};
  return ref.watch(myPermissionsProvider).any(either.contains);
});

/// The document an estimate is asked for.
typedef SalesContributionKey = ({String workspaceId, SalesContributionSource source, String id});

/// What one document is estimated to earn. Null when there is nothing to say, and nothing is asked for whoever may not
/// see costs. A failure is traced here, without any amount, and stays an error the page words.
final salesContributionProvider = FutureProvider.autoDispose.family<SalesContribution?, SalesContributionKey>(
  (ref, key) async {
    if (!ref.watch(maySeeContributionProvider)) return null;
    try {
      return await ref.watch(salesContributionReaderProvider).contribution(key.workspaceId, key.source, key.id);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'an estimated contribution was not read', error: e, stackTrace: st);
      rethrow;
    }
  },
  retry: (_, _) => null,
  name: 'salesContributionProvider',
);
