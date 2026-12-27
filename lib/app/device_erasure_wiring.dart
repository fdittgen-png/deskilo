// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What this device keeps of the person's work in one business, and takes out once the server has erased their data there:
// their timer with its unsaved times, and the copies of what was read of the business. Nothing of another business goes.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/backend/operation_context.dart';
import '../core/cache/cache_store.dart';
import '../core/cache/target_cache_store.dart';
import '../features/plan/data/supabase_floor_plan_repository.dart';
import '../features/profile/providers/erasure_beside_seam.dart';
import '../features/projects/providers/time_draft_providers.dart';
import '../features/reservations/data/supabase_reservation_repository.dart';
import '../features/workspace/data/supabase_settings_repository.dart';
import '../features/workspace/providers/operation_context_providers.dart' show personalContextProvider;
import '../features/workspace/providers/workspace_providers.dart' show currentAccountIdProvider, myWorkspacesProvider;

/// Takes the timer of the person and the copies of one business out of the device. All it needs is taken when it is
/// prepared, for the lists no longer name the business by the time it runs.
final Override deviceErasureFromApp = erasureOnDeviceProvider.overrideWith((ref, workspace) {
  final timer = ref.watch(timeDraftStoreProvider(workspace));
  final cache = ref.watch(cacheStoreProvider);
  final networkId = ref.watch(myWorkspacesProvider).value?.where((w) => w.id == workspace).firstOrNull?.networkId;
  final namespace = _namespaceOf(
    workspace,
    account: ref.watch(currentAccountIdProvider),
    networkId: networkId,
    // only a server from before the birth record needs to be named by its installation
    installation: networkId?.isEmpty ?? false ? ref.watch(personalContextProvider).value?.homeInstallationId : null,
  );
  // side by side: a key store that does not answer leaves the copies no reason to stay
  return () => Future.wait([timer.wipe(), _forgetCopies(cache, workspace, namespace)]);
});

/// Under which name the copies of a business of this installation are kept for [account]; null where it cannot be known.
String? _namespaceOf(String workspace, {String? account, String? networkId, String? installation}) {
  if (account == null || networkId == null || (networkId.isEmpty && installation == null)) return null;
  return WorkspaceContext.namespaceOf(
    WorkspaceTarget.stored(networkId: networkId, installationId: installation ?? '', workspaceId: workspace),
    account,
  );
}

/// Drops every copy [cache] has of the business [workspace].
Future<void> _forgetCopies(CacheStore cache, String workspace, String? namespace) async {
  await SupabaseFloorPlanRepository.forgetCopies(cache, workspace);
  await SupabaseReservationRepository.forgetCopies(cache, workspace);
  await SupabaseSettingsRepository.forgetCopies(cache, workspace);
  if (namespace != null) await TargetCacheStore.forgetCopies(cache, namespace);
}
