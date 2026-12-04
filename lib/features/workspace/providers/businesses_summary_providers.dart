// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- what the summary of a person's businesses reads: the businesses with their figures (one read on the
// personal client), the decision lines waiting for the person in each business (read per business with the inbox's
// own rule, each on its own: one that fails never hides the others), where the person chose to open, and whether
// they open on the summary. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart' show personalClientProvider;
import '../../../core/storage/start_page_store.dart';
import '../../events/domain/workspace_event.dart' show eventsAwaitingDecisionBy;
import '../../events/providers/event_providers.dart' show eventRepositoryProvider;
import '../data/supabase_businesses_summary.dart';
import '../domain/businesses_summary.dart';
import '../domain/workspace_feature.dart';
import 'workspace_providers.dart';

/// Where the summary is read. The Demo overrides it.
final businessesSummaryPortProvider = Provider<BusinessesSummaryPort>(
  (ref) => SupabaseBusinessesSummary(ref.watch(personalClientProvider)),
);

/// The businesses the person runs, with their figures.
final businessesSummaryProvider = FutureProvider.autoDispose<List<BusinessSummary>>(
  (ref) => ref.watch(businessesSummaryPortProvider).read(),
);

/// How many events of [workspaceId] wait for the person's decision: the inbox's own rule, read for that business.
final businessDecisionsProvider = FutureProvider.autoDispose.family<int, String>((ref, workspaceId) async {
  final member = (await ref.watch(myMembershipsProvider.future)).where((m) => m.workspaceId == workspaceId).firstOrNull;
  if (member == null) return 0;
  final repository = ref.watch(eventRepositoryProvider);
  final events = await repository.fetchEvents(workspaceId);
  final policies = await repository.fetchValidationPolicies(workspaceId);
  final decisions = await repository.fetchDecisions(workspaceId, [for (final e in events) e.id]);
  return eventsAwaitingDecisionBy(member, events, policies: policies, decisions: decisions).length;
});

/// Where a person who runs several businesses opens on this device.
final startPageStoreProvider = Provider<StartPageStore>((ref) => const PrefsStartPageStore());

/// The person's choice of where to open; the summary until they choose otherwise.
final startPageProvider = FutureProvider<StartPage>((ref) async {
  final account = ref.watch(currentAccountIdProvider);
  if (account == null) return StartPage.summary;
  return ref.watch(startPageStoreProvider).read(account);
});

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
  // a source that failed opens where the person opened before
  if (memberships.hasError || workspaces.hasError || page.hasError) return false;
  if (memberships.isLoading || workspaces.isLoading || page.isLoading) return null;
  return opensOnSummary(
    featureOn: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.businessesSummary),
    businessesRun: businessesRunBy(memberships.value ?? const [], workspaces.value ?? const []),
    lastBusinessChosen: page.value == StartPage.lastBusiness,
  );
});
