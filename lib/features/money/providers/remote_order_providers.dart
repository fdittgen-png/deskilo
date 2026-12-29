// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the orders with businesses on other servers are read and changed.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/remote_order_commands.dart';
import '../data/supabase_remote_order_repository.dart';
import '../domain/remote_order.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../domain/remote_order.dart';

/// The orders with businesses on other servers; the Demo answers from memory.
final remoteOrderRepositoryProvider = Provider<RemoteOrderRepository>(
  (ref) => SupabaseRemoteOrderRepository(ref.watch(moneyClientProvider)),
);

/// What a person does with them.
final remoteOrderCommandProvider = Provider<RemoteOrderCommands>(
  (ref) => RemoteOrderCommands(ref.watch(remoteOrderRepositoryProvider)),
);

/// The last orders of a business with others on other servers, for the lists and for what waits.
final remoteOrdersProvider = FutureProvider.autoDispose.family<List<RemoteOrder>, String>(
  (ref, workspaceId) => ref.watch(remoteOrderRepositoryProvider).of(workspaceId),
  retry: (_, _) => null,
  name: 'remoteOrdersProvider',
);

/// What stands between two servers for one document, whatever its age; null when it never went to another server.
final remoteOrderProvider = FutureProvider.autoDispose.family<RemoteOrder?, ({String workspaceId, String documentId})>(
  (ref, of) async => remoteOrderOf(
    await ref.watch(remoteOrderRepositoryProvider).of(of.workspaceId, documentId: of.documentId),
    of.documentId,
  ),
  retry: (_, _) => null,
  name: 'remoteOrderProvider',
);
