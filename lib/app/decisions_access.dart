// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who opens the page of the decisions and alerts: whoever uses the messages, whoever administers the business, and
// whoever has a decision waiting. The bell, the links and the address ask the same question, so none of them leads to a
// page that turns the person away.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/settled_value.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/events/providers/event_providers.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The businesses whose decisions the person came to from a request of their own, as their calendar in Me names it.
class _AskedThere extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    // another person has asked for nothing here
    ref.watch(authStateProvider.select((signedIn) => signedIn.value));
    return const {};
  }

  /// The person has a request of their own in [workspaceId] and goes to read it.
  void came(String workspaceId) => state = {...state, workspaceId};
}

/// Where the person has a request of their own to read.
final askedThereProvider = NotifierProvider<_AskedThere, Set<String>>(_AskedThere.new, name: 'askedThereProvider');

/// Whether the address of the decisions opens in the open business: for whoever opens the page from there, and for
/// whoever comes to read what was decided on a request of their own.
final readsDecisionsProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(opensDecisionsProvider) || ref.watch(askedThereProvider).contains(ref.watch(activeWorkspaceIdProvider).value),
  name: 'readsDecisionsProvider',
);

/// Whether the person opens the page of the decisions in the open business.
final opensDecisionsProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.useMessages) ||
      (ref.watch(myMemberProvider).settled?.canAdminister ?? false) ||
      (ref.watch(myPendingEventsProvider).settled?.isNotEmpty ?? false),
  name: 'opensDecisionsProvider',
);
