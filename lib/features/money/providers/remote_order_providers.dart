// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the orders with businesses on other servers are read and changed.
import 'package:flutter/foundation.dart' show immutable, listEquals;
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
Future<List<RemoteOrder>> _shown(Ref ref, String workspaceId, {String? documentId, List<String>? documents}) async {
  final filming = ref.watch(recordingPrivacyProvider);
  final repository = ref.watch(remoteOrderRepositoryProvider);
  final orders = documents == null
      ? await repository.of(workspaceId, documentId: documentId)
      : await repository.ofDocuments(workspaceId, documents);
  return filming ? [for (final o in orders) recordingRemoteOrder(o)] : orders;
}

/// The orders of a business with others on other servers: every one that waits, and the last of the others.
final remoteOrdersProvider = FutureProvider.autoDispose.family<List<RemoteOrder>, String>(
  _shown,
  retry: (_, _) => null,
  name: 'remoteOrdersProvider',
);

/// The documents a list of orders shows, as the question about their status names them.
@immutable
class RemoteOrderDocuments {
  /// Those of [ids], in whatever order they are shown.
  RemoteOrderDocuments(this.workspaceId, Iterable<String> ids) : ids = List.unmodifiable(ids.toSet().toList()..sort());

  final String workspaceId;
  final List<String> ids;

  @override
  bool operator ==(Object other) =>
      other is RemoteOrderDocuments && other.workspaceId == workspaceId && listEquals(other.ids, ids);

  @override
  int get hashCode => Object.hash(workspaceId, Object.hashAll(ids));
}

/// The orders with other servers of the documents a list shows, however old they are.
final remoteOrdersOfDocumentsProvider = FutureProvider.autoDispose.family<List<RemoteOrder>, RemoteOrderDocuments>(
  (ref, of) => _shown(ref, of.workspaceId, documents: of.ids),
  retry: (_, _) => null,
  name: 'remoteOrdersOfDocumentsProvider',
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
