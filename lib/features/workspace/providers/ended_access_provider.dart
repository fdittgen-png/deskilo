// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which businesses ended a membership of the signed-in person after a move. It stands here because the pages of several features tell
// the person, and with it the server of a move, which the pages of the move read as well.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/context_client_providers.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/storage/active_workspace_store.dart';
import '../../../core/trace/trace_logger.dart';
import '../data/supabase_business_move_repository.dart';
import '../domain/business_move.dart';
import 'workspace_providers.dart';

/// The move on the server the selected business is on.
final businessMoveRepositoryProvider = Provider<BusinessMoveRepository>(
  (ref) => SupabaseBusinessMoveRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// The businesses that ended a membership of the signed-in person after a move. Nothing when this server cannot say it: the notice is
/// no reason to hold up a page.
final endedAccessProvider = FutureProvider.autoDispose<List<String>>(
  (ref) async {
    try {
      return await ref.watch(businessMoveRepositoryProvider).endedAccess();
    } on Object catch (error, st) {
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'ended memberships not read', error: error, stackTrace: st);
      return const [];
    }
  },
  retry: (_, _) => null,
  name: 'endedAccessProvider',
);

/// This app reaches no server under the number a notice or a message names, so nobody can be asked where the business went.
class MoveServerUnknown implements Exception {
  const MoveServerUnknown();
}

/// The move as the server behind a client tells it.
final moveRepositoryOnProvider = Provider<BusinessMoveRepository Function(SupabaseClient client)>((ref) => SupabaseBusinessMoveRepository.new);

/// Asks the server with the number [server], and no other, where [business] went: the one the person is signed in to, or a connected one.
/// The selected business does not matter: another server can hold the same business and would give its own answer.
final askMoveServerProvider = Provider<Future<BusinessMoved?> Function({required String server, required String business})>(
  (ref) => ({required server, required business}) async {
    final on = ref.read(moveRepositoryOnProvider);
    final person = await ref.read(personalContextProvider.future);
    if (person?.homeInstallationId == server) return on(ref.read(personalClientProvider)).moved(business);
    final pool = ref.read(connectedInstallationsProvider);
    final connected = (await pool.list()).where((c) => c.installationId == server).firstOrNull;
    if (connected == null) throw const MoveServerUnknown();
    return pool.use(connected.endpoint.url, (client) => on(client).moved(business));
  },
);

/// Where a business is that need not be the selected one, by the server the question belongs to. While the app is filmed the new server and
/// its address are invented ones.
final movedOnServerProvider = FutureProvider.autoDispose.family<BusinessMoved?, ({String server, String business})>(
  (ref, asked) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final moved = await ref.watch(askMoveServerProvider)(server: asked.server, business: asked.business);
    if (!filmed || moved == null) return moved;
    return moved.shownAs(name: recordingName(moved.address, moved.name), address: recordingReference(moved.address));
  },
  retry: (_, _) => null,
  name: 'movedOnServerProvider',
);

/// The business this device opened last for the signed-in account, when it is on the account's list no more because its old records are
/// gone after a move: the server that keeps that list, its number there and its name. Null otherwise, and when the server cannot say it.
final movedGoneProvider = FutureProvider.autoDispose<({String server, String id, String business})?>(
  (ref) async {
    final account = ref.watch(currentAccountIdProvider);
    if (account == null) return null;
    final store = ref.watch(activeWorkspaceStoreProvider);
    final mine = ref.watch(myWorkspacesProvider.future);
    final person = ref.watch(personalContextProvider.future);
    try {
      final last = await store.read(account);
      if (last == null || (await mine).any((w) => w.id == last)) return null;
      // only businesses of the server the person is signed in to are kept as the last one
      final server = (await person)?.homeInstallationId;
      if (server == null || !ref.mounted) return null;
      final moved = await ref.watch(movedOnServerProvider((server: server, business: last)).future);
      return moved != null && moved.gone ? (server: server, id: last, business: moved.business) : null;
    } on Object catch (error, st) {
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'last business not asked about', error: error, stackTrace: st);
      return null;
    }
  },
  retry: (_, _) => null,
  name: 'movedGoneProvider',
);
