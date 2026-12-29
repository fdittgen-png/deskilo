// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the owner of a business reads and does about its move to another server. The answer, with the release in it, lives as long
// as the page that shows it: nothing keeps it on the device.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/backend/installation_asked.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/data/new_server_line.dart';
import '../../workspace/data/supabase_business_move_repository.dart';
import '../../workspace/domain/business_move.dart';
import '../../workspace/providers/operation_context_providers.dart';

/// The move on the server the selected business is on.
final businessMoveRepositoryProvider = Provider<BusinessMoveRepository>(
  (ref) => SupabaseBusinessMoveRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// Reads the line a new server gave out: the place it names, or why it names none.
final readPlaceLineProvider = Provider<({NewServerPlace? place, PlaceTextProblem? problem}) Function(String text)>(
  (ref) => readNewServerLine,
);

/// Asks the server at an address which installation it is.
final installationAtProvider = Provider<Future<String> Function(BackendEndpoint endpoint)>((ref) => installationIdAt);

/// The line the form opens with for a business: empty, but in the Demo the one of its made-up new server.
final offeredPlaceLineProvider = Provider<String Function(String workspaceId)>((ref) => (_) => '');

/// Whether the page asks for the second factor before the yes is sent. Not in the Demo, which has no account to ask it of.
final moveAsksSecondFactorProvider = Provider<bool>((ref) => true);

/// What the page knows of a move: how far it is, that the second factor is missing, or that the server does not know moves.
class BusinessMoveSeen {
  const BusinessMoveSeen(BusinessMove this.move) : locked = false;

  /// The session has no second factor.
  const BusinessMoveSeen.locked() : move = null, locked = true;

  /// The server is older than the move.
  const BusinessMoveSeen.unknownHere() : move = null, locked = false;

  final BusinessMove? move;
  final bool locked;
}

/// Whether [error] is the server asking for the second factor.
bool _asksSecondFactor(Object error) =>
    serverErrorCode(error) == DkCode.dkr27 && (serverErrorDetails(error) ?? '').contains('"second_factor"');

/// How far the move of the business is. While the app is filmed the server, its address and the release are invented ones.
final businessMoveProvider = FutureProvider.autoDispose.family<BusinessMoveSeen, String>(
  (ref, workspaceId) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final repository = ref.watch(businessMoveRepositoryProvider);
    try {
      final move = await repository.move(workspaceId);
      if (!filmed || move.agreedAt == null) return BusinessMoveSeen(move);
      return BusinessMoveSeen(move.shownAs(
        name: recordingName(move.address, move.name),
        address: recordingReference(move.address),
        release: switch (move.release) { null => null, final release => recordingReference(release) },
      ));
    } on Object catch (error, st) {
      final seen = _asksSecondFactor(error)
          ? const BusinessMoveSeen.locked()
          : serverErrorCode(error) == PgCode.pgrstFunctionNotFound
          ? const BusinessMoveSeen.unknownHere()
          : null;
      if (seen == null) rethrow;
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'the move is not told yet', error: error, stackTrace: st);
      return seen;
    }
  },
  retry: (_, _) => null,
  name: 'businessMoveProvider',
);

/// Reads the move of a business once more.
final readMoveAgainProvider = Provider<void Function(String workspaceId)>(
  (ref) => (workspaceId) => ref.invalidate(businessMoveProvider(workspaceId)),
);

/// Sends the owner's yes to a place. Done or not, the page reads the move again.
final agreeToMoveProvider = Provider<Future<void> Function(String workspaceId, NewServerPlace place)>(
  (ref) => (workspaceId, place) async {
    try {
      await ref.read(businessMoveRepositoryProvider).agree(workspaceId, place);
    } finally {
      ref.invalidate(businessMoveProvider(workspaceId));
    }
  },
);
