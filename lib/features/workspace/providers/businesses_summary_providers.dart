// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- what the summary of a person's businesses reads: the businesses with their figures (one read on the
// personal client), where the person chose to open, and whether they open on the summary. The Demo overrides the
// port; the decisions waiting in each business are read beside the page (lib/app/desk_businesses).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart' show personalClientProvider;
import '../../../core/storage/start_page_store.dart';
import '../data/supabase_businesses_summary.dart';
import '../domain/businesses_summary.dart';
import '../domain/workspace_feature.dart';
import 'workspace_providers.dart';

export '../domain/businesses_summary.dart' show BusinessSummary, BusinessesSummaryPort, businessesRunBy, summaryWithheldFor;

/// Where the summary is read. The Demo overrides it.
final businessesSummaryPortProvider = Provider<BusinessesSummaryPort>(
  (ref) => SupabaseBusinessesSummary(ref.watch(personalClientProvider)),
);

/// The businesses the person runs, with their figures.
final businessesSummaryProvider = FutureProvider.autoDispose<List<BusinessSummary>>(
  (ref) => ref.watch(businessesSummaryPortProvider).read(),
  name: 'businessesSummaryProvider',
);

/// Where a person who runs several businesses opens on this device. The Demo keeps it in memory.
final startPageStoreProvider = Provider<StartPageStore>((ref) => const PrefsStartPageStore());

/// The person's choice of where to open; the summary until they choose otherwise.
final startPageProvider = FutureProvider<StartPage>((ref) async {
  final account = ref.watch(currentAccountIdProvider);
  if (account == null) return StartPage.summary;
  return ref.watch(startPageStoreProvider).read(account);
}, name: 'startPageProvider');

/// Keeps the person's choice of where to open.
Future<void> chooseStartPage(WidgetRef ref, StartPage page) async {
  final account = ref.read(currentAccountIdProvider);
  if (account == null) return;
  await ref.read(startPageStoreProvider).write(account, page);
  ref.invalidate(startPageProvider);
}

/// Whether the person opens on the summary; null while that is not known yet.
final opensOnSummaryProvider = Provider<bool?>((ref) {
  final memberships = ref.watch(myMembershipsProvider);
  final workspaces = ref.watch(myWorkspacesProvider);
  final page = ref.watch(startPageProvider);
  // the workspace's own features, never the defaults that stand in while they load
  final features = ref.watch(enabledFeaturesProvider);
  // a source that failed opens where the person opened before
  if (memberships.hasError || workspaces.hasError || page.hasError || features.hasError) return false;
  if (memberships.isLoading || workspaces.isLoading || page.isLoading || features.isLoading) return null;
  return opensOnSummary(
    featureOn: features.requireValue.contains(WorkspaceFeature.businessesSummary),
    businessesRun: businessesRunBy(memberships.requireValue, workspaces.requireValue),
    lastBusinessChosen: page.value == StartPage.lastBusiness,
  );
});
