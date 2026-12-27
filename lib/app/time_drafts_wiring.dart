// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whose timer the device keeps: the one of the account that is signed in, on the server the business is on. Signing out
// leaves it, for it is work nobody else has; erasing one's data in the business takes it out.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/backend/auth_secret_store.dart';
import '../core/backend/context_client_providers.dart' show personalClientProvider, selectedWorkspaceHostProvider;
import '../core/storage/device_store.dart';
import '../features/projects/data/time_draft_store.dart';
import '../features/projects/providers/time_draft_providers.dart';
import '../features/workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../features/workspace/providers/workspace_providers.dart' show currentAccountIdProvider, myMemberProvider;

/// Keeps the timer in the app's secure store (main.dart). Signed out there is nobody whose timer it is, and nothing is read.
final Override timeDraftStoreFromApp = timeDraftStoreProvider.overrideWith((ref, workspace) {
  final account = ref.watch(currentAccountIdProvider);
  if (account == null) return MemoryDeviceStore();
  // a business that is not the open one is on the installation the person is signed in to
  final host = ref.watch(selectedWorkspaceHostProvider);
  final client = ref.watch(
    host == null || host.workspaceId == workspace ? selectedWorkspaceClientProvider : personalClientProvider,
  );
  return timeDraftStore(
    const PlatformAuthSecretStore(),
    server: Uri.parse(client.rest.url).host,
    workspace: workspace,
    account: account,
  );
});

/// Keeps the timer of a visit in the stores [of] the visit gives each member; it is there for as long as the visit.
Override timeDraftsOfVisitFromApp(DeviceStore Function(String workspace, String member) of) =>
    timeDraftStoreProvider.overrideWith((ref, workspace) {
      final member = ref.watch(myMemberProvider.select((me) => me.value?.id));
      // before the visitor is known there is nobody whose timer it is
      return member == null ? MemoryDeviceStore() : of(workspace, member);
    });
