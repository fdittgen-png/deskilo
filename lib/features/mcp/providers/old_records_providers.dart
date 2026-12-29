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
import '../../workspace/domain/business_old_records.dart';
import '../../workspace/providers/move_server_providers.dart';
import 'business_moved_providers.dart';

export '../../workspace/providers/move_server_providers.dart' show MoveServer, ServerRead, oldRecordsRepositoryProvider, onlyOf, selectedMoveServerProvider;

/// How far the question about the old records of a business is; null on a server from before it. Once the deletion runs the server knows
/// no owner any more and refuses: then it is asked where the business went, so the page never ends in that refusal.
final oldRecordsProvider = FutureProvider.autoDispose.family<ServerRead<OldRecords?>, String>(
  (ref, workspaceId) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final server = ref.watch(selectedMoveServerProvider);
    ServerRead<OldRecords?> shown(OldRecords? read) =>
        ServerRead(server, workspaceId, filmed ? read?.shownAs(name: recordingName(workspaceId, read.name), address: recordingReference(read.address)) : read);
    try {
      return shown(await server.oldRecords.read(workspaceId));
    } on Object catch (error, st) {
      final code = serverErrorCode(error);
      if (code == PgCode.pgrstFunctionNotFound) {
        TraceLogger.instance.log(TraceLevel.info, 'instance', 'this server does not ask about old records', error: error, stackTrace: st);
        return shown(null);
      }
      if (code != DkCode.dkr27) rethrow;
      final moved = await server.move.moved(workspaceId);
      if (moved == null || !moved.gone) rethrow;
      return shown(OldRecords.gone(moved.address));
    }
  },
  retry: (_, _) => null,
  name: 'oldRecordsProvider',
);

/// The question of one business on one server, as every step of the owner takes it.
typedef OldRecordsRead = ServerRead<OldRecords?>;

/// The server of [of] by its address, an invented one while the app is filmed.
String shownServerName(WidgetRef ref, OldRecordsRead of) {
  final name = of.server.oldRecords.serverName;
  return ref.watch(recordingPrivacyProvider) ? recordingReference(name) : name;
}

/// What the page of the old records does. Each step takes the read it was pressed on and speaks to its server about its business, never to
/// what is selected by then. Done or not, the page and the one the members read ask again.
class OldRecordsCommands {
  const OldRecordsCommands(this._ref);

  final Ref _ref;

  /// Runs [step] on the server of [of] and lets both pages read again.
  Future<T> _then<T>(OldRecordsRead of, Future<T> Function(OldRecordsRepository repository) step) async {
    try {
      return await step(of.server.oldRecords);
    } finally {
      readAgain(of.business);
    }
  }

  /// The file of what only the server of [of] knows.
  Future<OldRecordsFile> file(OldRecordsRead of) => of.server.oldRecords.file(of.business);

  /// Says that the file was saved with so many [lines], or null: that it is not needed.
  Future<void> fileDone(OldRecordsRead of, int? lines) => _then(of, (r) => r.fileDone(of.business, lines));

  /// The owner's yes, with the typed [name]. While the app is filmed they type the invented one, and the server gets the real one.
  Future<void> yes(OldRecordsRead of, String name) =>
      _then(of, (r) => r.answer(of.business, yes: true, name: of.value?.nameToSend(name) ?? name));

  /// The owner's no, which also takes a yes back; gives back when the question comes again.
  Future<DateTime?> no(OldRecordsRead of) => _then(of, (r) async => (await r.answer(of.business, yes: false)).asksAt);

  /// Reads how far the question is once more.
  void readAgain(String workspaceId) => _ref
    ..invalidate(oldRecordsProvider(workspaceId))
    ..invalidate(businessMovedProvider(workspaceId));
}

/// The steps of the page of the old records.
final oldRecordsCommandsProvider = Provider<OldRecordsCommands>(OldRecordsCommands.new);
