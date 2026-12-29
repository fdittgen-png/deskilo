// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the owner of a business that moved reads and does about its old records on this server.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/data/supabase_old_records_repository.dart';
import '../../workspace/domain/business_old_records.dart';
import '../../workspace/providers/operation_context_providers.dart';
import 'business_move_providers.dart';
import 'business_moved_providers.dart';

/// The question on the server the selected business is on.
final oldRecordsRepositoryProvider = Provider<OldRecordsRepository>(
  (ref) => SupabaseOldRecordsRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// How far the question about the old records of a business is; null on a server from before it. Once the deletion runs the server knows
/// no owner any more and refuses: then it is asked where the business went, so the page never ends in that refusal.
final oldRecordsProvider = FutureProvider.autoDispose.family<OldRecords?, String>(
  (ref, workspaceId) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final repository = ref.watch(oldRecordsRepositoryProvider);
    final move = ref.watch(businessMoveRepositoryProvider);
    OldRecords shown(OldRecords read) => filmed && read.address.isNotEmpty ? read.shownAt(recordingReference(read.address)) : read;
    try {
      return shown(await repository.read(workspaceId));
    } on Object catch (error, st) {
      final code = serverErrorCode(error);
      if (code == PgCode.pgrstFunctionNotFound) {
        TraceLogger.instance.log(TraceLevel.info, 'instance', 'this server does not ask about old records', error: error, stackTrace: st);
        return null;
      }
      if (code != DkCode.dkr27) rethrow;
      final moved = await move.moved(workspaceId);
      if (moved == null || !moved.gone) rethrow;
      return shown(OldRecords.gone(moved.address));
    }
  },
  retry: (_, _) => null,
  name: 'oldRecordsProvider',
);

/// What the page of the old records does. Done or not, the page and the one the members read ask the server again.
class OldRecordsCommands {
  const OldRecordsCommands(this._ref);

  final Ref _ref;

  /// Runs [step] and lets both pages read again.
  Future<T> _then<T>(String workspaceId, Future<T> Function(OldRecordsRepository repository) step) async {
    try {
      return await step(_ref.read(oldRecordsRepositoryProvider));
    } finally {
      _ref
        ..invalidate(oldRecordsProvider(workspaceId))
        ..invalidate(businessMovedProvider(workspaceId));
    }
  }

  /// The file of what only this server knows.
  Future<OldRecordsFile> file(String workspaceId) => _ref.read(oldRecordsRepositoryProvider).file(workspaceId);

  /// Says that the file was saved with so many [lines], or null: that it is not needed.
  Future<void> fileDone(String workspaceId, int? lines) => _then(workspaceId, (r) => r.fileDone(workspaceId, lines));

  /// The owner's yes, with the typed [name].
  Future<void> yes(String workspaceId, String name) => _then(workspaceId, (r) => r.answer(workspaceId, yes: true, name: name));

  /// The owner's no, which also takes a yes back; gives back when the question comes again.
  Future<DateTime?> no(String workspaceId) => _then(workspaceId, (r) async => (await r.answer(workspaceId, yes: false)).asksAt);

  /// Reads how far the question is once more.
  void readAgain(String workspaceId) => _ref
    ..invalidate(oldRecordsProvider(workspaceId))
    ..invalidate(businessMovedProvider(workspaceId));
}

/// The steps of the page of the old records.
final oldRecordsCommandsProvider = Provider<OldRecordsCommands>(OldRecordsCommands.new);
