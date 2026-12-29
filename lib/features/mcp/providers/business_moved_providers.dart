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
import '../../workspace/providers/workspace_providers.dart';
import 'business_move_providers.dart';

/// Where the business is now; null when it is here. A server that does not know the question has let nothing go. While the app is
/// filmed the new server and its address are invented ones. Without a connection it is asked again by itself, ever more rarely.
final businessMovedProvider = FutureProvider.family<BusinessMoved?, String>(
  (ref, workspaceId) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final repository = ref.watch(businessMoveRepositoryProvider);
    try {
      final moved = await repository.moved(workspaceId);
      if (!filmed || moved == null) return moved;
      return moved.shownAs(name: recordingName(moved.address, moved.name), address: recordingReference(moved.address));
    } on Object catch (error, st) {
      if (serverErrorCode(error) != PgCode.pgrstFunctionNotFound) rethrow;
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'this server does not tell of moves', error: error, stackTrace: st);
      return null;
    }
  },
  retry: (count, error) => isTransientNetworkFailure(error) ? Duration(seconds: min(10 * (count + 1), 300)) : null,
  name: 'businessMovedProvider',
);

/// The businesses the person chose to look into although they have moved, as long as the app runs.
class LookedInto extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  /// The person has read where [workspaceId] is and goes on into it.
  void add(String workspaceId) => state = {...state, workspaceId};
}

/// Which moved businesses the person looks into.
final lookedIntoProvider = NotifierProvider<LookedInto, Set<String>>(LookedInto.new);

/// Reads where a business is once more.
final readMovedAgainProvider = Provider<void Function(String workspaceId)>(
  (ref) => (workspaceId) => ref.invalidate(businessMovedProvider(workspaceId)),
);

/// What the router knows of the move of the selected business.
enum MovedFact {
  /// Not read yet, or there is no connection: nobody is sent anywhere.
  unknown,

  /// It is on this server.
  here,

  /// It has moved, or the server failed to say so: its page comes first.
  pageFirst,

  /// It has moved, and the person looks at what is left here.
  lookedInto,
}

/// The fact for the selected business.
final movedFactProvider = Provider<MovedFact>((ref) {
  final id = ref.watch(currentWorkspaceProvider).settled?.id;
  if (id == null) return MovedFact.unknown;
  final looked = ref.watch(lookedIntoProvider.select((ids) => ids.contains(id)));
  return switch (ref.watch(businessMovedProvider(id))) {
    AsyncValue(hasValue: true, value: null) => MovedFact.here,
    AsyncValue(hasValue: true) => looked ? MovedFact.lookedInto : MovedFact.pageFirst,
    AsyncValue(:final error?) when !isTransientNetworkFailure(error) => looked ? MovedFact.lookedInto : MovedFact.pageFirst,
    _ => MovedFact.unknown,
  };
});
