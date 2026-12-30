// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which businesses ended a membership of the signed-in person after a move. It stands here because the pages of several features tell
// the person, and with it the server of a move, which the pages of the move read as well.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/storage/active_workspace_store.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/business_move.dart';
import 'move_server_providers.dart';
import 'workspace_providers.dart';

export 'move_server_providers.dart';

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

/// Where a business is that need not be the selected one, by the server the question belongs to. While the app is filmed the new server and
/// its address are invented ones.
final movedOnServerProvider = FutureProvider.autoDispose.family<ServerRead<BusinessMoved?>, ({String server, String business})>(
  (ref, asked) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final server = await ref.watch(moveServerProvider(asked.server).future);
    final moved = await server.move.moved(asked.business);
    return ServerRead(
      server,
      asked.business,
      !filmed || moved == null
          ? moved
          : moved.shownAs(
              name: recordingName(moved.address, moved.name),
              address: recordingReference(moved.address),
              business: recordingName(asked.business, moved.business),
            ),
    );
  },
  retry: (_, _) => null,
  name: 'movedOnServerProvider',
);

/// Reaches the named server once more and asks it again where the business is.
final askNamedServerAgainProvider = Provider<void Function(({String server, String business}) asked)>(
  (ref) => (asked) => ref
    ..invalidate(moveServerProvider(asked.server))
    ..invalidate(movedOnServerProvider(asked)),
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
      final moved = (await ref.watch(movedOnServerProvider((server: server, business: last)).future)).value;
      return moved != null && moved.gone ? (server: server, id: last, business: moved.business) : null;
    } on Object catch (error, st) {
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'last business not asked about', error: error, stackTrace: st);
      return null;
    }
  },
  retry: (_, _) => null,
  name: 'movedGoneProvider',
);
