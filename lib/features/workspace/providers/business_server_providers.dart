// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The server a business lives on: as the messenger and the account pages name it (its source), as a client that speaks to
// it, and as the address and key a person is sent to. A business on a connected server is never answered by the one the
// app is signed in to, not even while the connection is missing.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/connection_outcome.dart';
import '../../../core/backend/context_client_providers.dart';
import '../data/supabase_workspace_repository.dart';
import '../domain/workspace.dart';
import '../domain/workspace_feature.dart';
import 'operation_context_providers.dart';

/// The server of the open business: the address of the connected one, '' for the server the app is signed in to.
final openBusinessSourceProvider = Provider<String>(
  (ref) => ref.watch(selectedWorkspaceHostProvider)?.source ?? '',
  name: 'openBusinessSourceProvider',
);

/// The server of the business of an id, as [openBusinessSourceProvider] names it. Two servers may hold the same id: the open
/// one is meant.
final businessSourceProvider = Provider.family<String, String>((ref, id) {
  final host = ref.watch(selectedWorkspaceHostProvider);
  return host != null && host.workspaceId == id ? host.source : '';
}, name: 'businessSourceProvider');

/// The client that speaks to the server of the business of an id. While a connected server is missing it refuses every use
/// with the reason.
final businessClientProvider = Provider.autoDispose.family<SupabaseClient, String>(
  (ref, id) => ref.watch(ref.watch(businessSourceProvider(id)).isEmpty ? personalClientProvider : selectedWorkspaceClientProvider),
  name: 'businessClientProvider',
);

/// Address and public key of the server of the business of an id, for whoever is invited to it. Fails while the server is
/// no longer connected; it never names another one instead.
final businessServerProvider = FutureProvider.autoDispose.family<BackendEndpoint, String>((ref, id) async {
  final source = ref.watch(businessSourceProvider(id));
  if (source.isEmpty) return ref.watch(activeBackendProvider.future);
  final connected = await ref.watch(connectedSourcesProvider.future);
  return connected.where((c) => c.endpoint.url == source).firstOrNull?.endpoint ??
      (throw ConnectionFailure(source, ConnectionFailureReason.notConnected));
}, retry: (_, _) => null, name: 'businessServerProvider');

/// Asks once more for the server of the business [id], after it could not be named.
void readBusinessServerAgain(WidgetRef ref, String id) => ref
  ..invalidate(connectedSourcesProvider)
  ..invalidate(businessServerProvider(id));

/// The server an invitation to the business [id] names, read once more when the last answer was a failure. Whoever asks
/// watches [businessServerProvider] meanwhile.
Future<BackendEndpoint> serverToInviteTo(WidgetRef ref, String id) {
  if (ref.read(businessServerProvider(id)).hasError) readBusinessServerAgain(ref, id);
  return ref.read(businessServerProvider(id).future);
}

/// Whether push is on in [business], as far as its own row says it.
bool pushOnIn(Workspace business) => effectiveFeatures(
  resolveEnabledFeatures(business.featureFlags),
  country: business.countryCode,
  withoutNeeds: needsLeftOut(business.featureFlags, null),
).contains(WorkspaceFeature.pushNotifications);

/// Reads who the person is on the server of a client, in the businesses there that have push on.
final pushMembersReaderProvider = Provider<Future<List<String>> Function(SupabaseClient client)>(
  (ref) => (client) async {
    final server = SupabaseWorkspaceRepository(client);
    final (businesses, members) = await (server.fetchMyWorkspaces(), server.fetchMyMembers()).wait;
    final on = {for (final business in businesses) if (pushOnIn(business)) business.id};
    return [for (final member in members) if (on.contains(member.workspaceId)) member.id];
  },
  name: 'pushMembersReaderProvider',
);
