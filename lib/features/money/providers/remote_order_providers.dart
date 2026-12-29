// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the orders with businesses on other servers are read and changed.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../application/remote_order_commands.dart';
import '../data/supabase_remote_order_repository.dart';
import '../domain/remote_order.dart';
import 'credit_providers.dart' show moneyClientProvider;
import 'recorded_other_servers.dart';

export '../domain/remote_order.dart';

/// The orders with businesses on other servers; the Demo answers from memory.
final remoteOrderRepositoryProvider = Provider<RemoteOrderRepository>(
  (ref) => SupabaseRemoteOrderRepository(ref.watch(moneyClientProvider)),
);

/// What a person does with them.
final remoteOrderCommandProvider = Provider<RemoteOrderCommands>(
  (ref) => RemoteOrderCommands(ref.watch(remoteOrderRepositoryProvider)),
);

/// The orders as the pages show them: while the app is filmed no word of the other business is among them.
Future<List<RemoteOrder>> _shown(Ref ref, String workspaceId, {String? documentId}) async {
  final filming = ref.watch(recordingPrivacyProvider);
  final orders = await ref.watch(remoteOrderRepositoryProvider).of(workspaceId, documentId: documentId);
  return filming ? [for (final o in orders) recordingRemoteOrder(o)] : orders;
}

/// The last orders of a business with others on other servers, for the lists and for what waits.
final remoteOrdersProvider = FutureProvider.autoDispose.family<List<RemoteOrder>, String>(
  _shown,
  retry: (_, _) => null,
  name: 'remoteOrdersProvider',
);

/// What stands between two servers for one document, whatever its age; null when it never went to another server.
final remoteOrderProvider = FutureProvider.autoDispose.family<RemoteOrder?, ({String workspaceId, String documentId})>(
  (ref, of) async => remoteOrderOf(
    await _shown(ref, of.workspaceId, documentId: of.documentId),
    of.documentId,
  ),
  retry: (_, _) => null,
  name: 'remoteOrderProvider',
);
