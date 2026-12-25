// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/ids/request_id.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_repository.dart';
import 'take_on_request_id.dart';

/// Hands [file] over to the business [workspaceId] and answers how it stands there, with the id the server gave it.
///
/// The same file goes under the same request id, so one whose answer was lost is not taken in twice. A stored answer
/// only says where the file stands: one that was taken back meanwhile is handed over again by a request of its own.
Future<TakeOnStanding> handOverTakeOnFile(TakeOnRepository repository, String workspaceId, TakeOnFile file) async {
  final standing = await repository.stage(workspaceId, file, requestId: takeOnRequestId(file));
  if (!standing.replayed || !standing.state.isTakenBack) return standing;
  return repository.stage(workspaceId, file, requestId: newRequestId());
}

/// Hands files over for the page. The run of a file uses [handOverTakeOnFile] itself.
class TakeOnHandOver {
  /// The command over the server's [_repository].
  const TakeOnHandOver(this._repository);

  final TakeOnRepository _repository;

  /// Hands [file] over to the business [workspaceId] and answers its id on the server.
  Future<String> handOver(String workspaceId, TakeOnFile file) async =>
      (await handOverTakeOnFile(_repository, workspaceId, file)).batchId;
}
