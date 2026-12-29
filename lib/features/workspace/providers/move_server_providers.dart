// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one server a page about a move speaks to. It is resolved once, by the number a notice or a message names or as the selected one, and
// handed down to every read and every step of the page: two connected servers can hold the same business, and each has its own answer.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/context_client_providers.dart';
import '../data/supabase_business_move_repository.dart';
import '../data/supabase_old_records_repository.dart';
import '../domain/business_move.dart';
import '../domain/business_old_records.dart';
import 'workspace_providers.dart';

/// The move on the server the selected business is on.
final businessMoveRepositoryProvider = Provider<BusinessMoveRepository>(
  (ref) => SupabaseBusinessMoveRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// The question about the old records on the server the selected business is on.
final oldRecordsRepositoryProvider = Provider<OldRecordsRepository>(
  (ref) => SupabaseOldRecordsRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// One server with all that the pages of a move ask it. Whoever holds it never reaches another one.
@immutable
class MoveServer {
  const MoveServer({required this.move, required this.oldRecords});

  /// Everything over the one [client].
  MoveServer.on(SupabaseClient client) : this(move: SupabaseBusinessMoveRepository(client), oldRecords: SupabaseOldRecordsRepository(client));

  final BusinessMoveRepository move;
  final OldRecordsRepository oldRecords;
}

/// An answer with the server and the business it belongs to. Every button of a page acts on exactly this, taken when it is pressed: the
/// selection can change while a second factor or a file dialog is open.
@immutable
class ServerRead<T> {
  const ServerRead(this.server, this.business, this.value);

  final MoveServer server;
  final String business;
  final T value;

  /// The key of the [step] for this business on this server, so that nothing typed or shown for one stays for another.
  Key keyOf(String step) => ValueKey((server, business, step));

  /// Whether it is the answer for [business] on [server].
  bool isOf(MoveServer? server, String? business) => identical(this.server, server) && this.business == business;
}

/// [read] as far as it is the answer for [business] on [server]. Riverpod keeps the last answer while another one loads; the one of another
/// server or business is no answer here, so the page waits, or says what failed, and shows nothing that acts.
AsyncValue<ServerRead<T>> onlyOf<T>(AsyncValue<ServerRead<T>> read, MoveServer? server, String business) {
  final last = read.value;
  if (last == null || last.isOf(server, business)) return read;
  if (read.hasError && !read.isLoading) return AsyncValue.error(read.error!, read.stackTrace!);
  return const AsyncValue.loading();
}

/// This app reaches no server under the number a notice or a message names, so nobody can be asked where the business went.
class MoveServerUnknown implements Exception {
  const MoveServerUnknown();
}

/// The server the selected business is on.
final selectedMoveServerProvider = Provider<MoveServer>(
  (ref) => MoveServer(move: ref.watch(businessMoveRepositoryProvider), oldRecords: ref.watch(oldRecordsRepositoryProvider)),
);

/// The server behind a client.
final moveServerOnProvider = Provider<MoveServer Function(SupabaseClient client)>((ref) => MoveServer.on);

/// The server with a number, whichever business is selected: the one the person is signed in to, or a connected one, whose client is held as
/// long as somebody looks. Once that connection ends it is resolved again, and refused rather than answered by another one.
final moveServerProvider = FutureProvider.autoDispose.family<MoveServer, String>(
  (ref, number) async {
    final on = ref.watch(moveServerOnProvider);
    final home = ref.watch(personalContextProvider.future);
    if ((await home)?.homeInstallationId == number) return on(ref.read(personalClientProvider));
    final pool = ref.read(connectedInstallationsProvider);
    final connected = (await pool.list()).where((c) => c.installationId == number).firstOrNull;
    if (connected == null) throw const MoveServerUnknown();
    final pin = await pool.pin(connected.endpoint.url);
    if (!ref.mounted) {
      pin.release();
      throw const MoveServerUnknown();
    }
    ref.onDispose(pin.release);
    unawaited(
      pin.ended.then((_) {
        if (ref.mounted) ref.invalidateSelf();
      }),
    );
    return on(pin.client);
  },
  retry: (_, _) => null,
  name: 'moveServerProvider',
);
