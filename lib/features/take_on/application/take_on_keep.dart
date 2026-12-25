// SPDX-License-Identifier: AGPL-3.0-or-later
import '../domain/take_on_batch.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_repository.dart';
import '../domain/take_on_workbook.dart';

/// Makes the files a person keeps of a file. Each is made of every line on the server, not of the ones a page has read.
/// It fails with a TakeOnFailure when they cannot be read.
class TakeOnKeep {
  /// The files to keep of what [_repository] holds.
  const TakeOnKeep(this._repository);

  final TakeOnRepository _repository;

  /// The refused lines of [batchId] in the shape of the template of [kind], each with what [reasonOf] says.
  Future<List<int>> refused(
    String workspaceId,
    String batchId,
    TakeOnKind kind,
    TakeOnFileWords words, {
    required String Function(TakeOnLineRefusal refusal) reasonOf,
  }) async {
    final rows = await _repository.allLines(workspaceId, batchId, filter: TakeOnFilter.refused);
    return takeOnRefusedFile(kind, rows, words, reasonOf: reasonOf);
  }

  /// The number of every line of [batchId] in the old system beside the one its record has here, by [records].
  Future<List<int>> numbers(
    String workspaceId,
    String batchId,
    TakeOnKind kind,
    TakeOnFileWords words, {
    required Future<Map<String, TakeOnRecord>> records,
  }) async {
    // the lines may fail first: then nobody waits for the records any more
    records.ignore();
    final rows = await _repository.allLines(workspaceId, batchId);
    return takeOnNumbersFile(kind, rows, await records, words);
  }
}
