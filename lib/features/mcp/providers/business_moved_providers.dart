// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the selected business has moved to another server. The router asks before it opens anything of the business, and the page
// that says where it is reads the same answer.
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/domain/business_move.dart';
import '../../workspace/providers/move_server_providers.dart';
import '../../workspace/providers/workspace_providers.dart';

/// Where the business is now; null when it is here. A server that does not know the question has let nothing go. While the app is
/// filmed the new server and its address are invented ones. Without a connection it is asked again by itself, ever more rarely.
final businessMovedProvider = FutureProvider.family<ServerRead<BusinessMoved?>, String>(
  (ref, workspaceId) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final server = ref.watch(selectedMoveServerProvider);
    ServerRead<BusinessMoved?> read(BusinessMoved? moved) => ServerRead(server, workspaceId, moved);
    try {
      final moved = await server.move.moved(workspaceId);
      if (!filmed || moved == null) return read(moved);
      return read(moved.shownAs(
        name: recordingName(moved.address, moved.name),
        address: recordingReference(moved.address),
        business: recordingName(workspaceId, moved.business),
      ));
    } on Object catch (error, st) {
      if (serverErrorCode(error) != PgCode.pgrstFunctionNotFound) rethrow;
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'this server does not tell of moves', error: error, stackTrace: st);
      return read(null);
    }
  },
  retry: (count, error) => isTransientNetworkFailure(error) ? Duration(seconds: min(10 * (count + 1), 300)) : null,
  name: 'businessMovedProvider',
);

/// The businesses the person chose to look into although they have moved, each on its server, as long as the app runs. The same business on
/// another server shows its own page first.
class LookedInto extends Notifier<Set<(MoveServer, String)>> {
  @override
  Set<(MoveServer, String)> build() => const {};

  /// The person has read [of], where the business is, and goes on into it.
  void add(ServerRead<BusinessMoved?> of) => state = {...state, (of.server, of.business)};
}

/// Which moved businesses the person looks into.
final lookedIntoProvider = NotifierProvider<LookedInto, Set<(MoveServer, String)>>(LookedInto.new);

/// Reads where a business is once more.
final readMovedAgainProvider = Provider<void Function(String workspaceId)>(
  (ref) => (workspaceId) => ref.invalidate(businessMovedProvider(workspaceId)),
);

/// What the router knows of the move of the selected business.
enum MovedFact {
  /// Not read yet, or the server did not say: nobody is sent anywhere, and a business that moved refuses every change by itself.
  unknown,

  /// It is on this server.
  here,

  /// It has moved: its page comes first.
  pageFirst,

  /// It has moved, and the person looks at what is left here.
  lookedInto,
}

/// The fact for the selected business.
final movedFactProvider = Provider<MovedFact>((ref) {
  final id = ref.watch(currentWorkspaceProvider).settled?.id;
  if (id == null) return MovedFact.unknown;
  final server = ref.watch(selectedMoveServerProvider);
  final looked = ref.watch(lookedIntoProvider.select((seen) => seen.contains((server, id))));
  // the last answer of another server says nothing about this one
  return switch (onlyOf(ref.watch(businessMovedProvider(id)), server, id)) {
    AsyncValue(value: ServerRead(value: null)) => MovedFact.here,
    AsyncValue(hasValue: true) => looked ? MovedFact.lookedInto : MovedFact.pageFirst,
    _ => MovedFact.unknown,
  };
});
