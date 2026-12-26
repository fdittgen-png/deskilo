// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whose timer the device keeps: the one of the account that is signed in, on the server the business is on. Signing out
// leaves it, for it is work nobody else has; erasing one's data in the business takes it out.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/backend/auth_secret_store.dart';
import '../core/storage/device_store.dart';
import '../features/profile/providers/erasure_beside_seam.dart';
import '../features/projects/data/time_draft_store.dart';
import '../features/projects/providers/time_draft_providers.dart';
import '../features/workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../features/workspace/providers/workspace_providers.dart' show currentAccountIdProvider, myMemberProvider;

/// Keeps the timer in the app's secure store (main.dart). Signed out there is nobody whose timer it is, and nothing is read.
final Override timeDraftStoreFromApp = timeDraftStoreProvider.overrideWith((ref, workspace) {
  final account = ref.watch(currentAccountIdProvider);
  if (account == null) return MemoryDeviceStore();
  return timeDraftStore(
    const PlatformAuthSecretStore(),
    server: Uri.parse(ref.watch(selectedWorkspaceClientProvider).rest.url).host,
    workspace: workspace,
    account: account,
  );
});

/// Takes the timer of the person out of the device with their data in the business.
final Override timeDraftErasureFromApp = erasureOnDeviceProvider.overrideWith(
  (ref, workspace) => ref.watch(timeDraftStoreProvider(workspace)).wipe,
);

/// Keeps the timer of a visit in the stores [of] the visit gives each member; it is there for as long as the visit.
Override timeDraftsOfVisitFromApp(DeviceStore Function(String workspace, String member) of) =>
    timeDraftStoreProvider.overrideWith((ref, workspace) {
      final member = ref.watch(myMemberProvider.select((me) => me.value?.id));
      // before the visitor is known there is nobody whose timer it is
      return member == null ? MemoryDeviceStore() : of(workspace, member);
    });
