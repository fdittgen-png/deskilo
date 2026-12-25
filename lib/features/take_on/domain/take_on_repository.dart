// SPDX-License-Identifier: AGPL-3.0-or-later
import 'take_on_batch.dart';
import 'take_on_file.dart';
import 'take_on_in_use.dart';

/// Which lines of a file are read.
enum TakeOnFilter {
  /// All of them.
  all,

  /// The ones that can be added or were.
  accepted,

  /// The ones that are not added.
  refused,

  /// The ones whose record was there before.
  known,

  /// The ones that resemble a record that is there.
  remarked;

  /// Whether [row] is one of them.
  bool holds(TakeOnRow row) => switch (this) {
    all => true,
    accepted => row.verdict == TakeOnVerdict.accepted,
    refused => row.verdict == TakeOnVerdict.refused,
    known => row.verdict == TakeOnVerdict.known,
    remarked => row.remarks.isNotEmpty,
  };
}

/// The files a business brings from another system. Every call throws a TakeOnFailure and nothing else.
abstract interface class TakeOnRepository {
  /// How many lines a page of [lines] holds unless the caller says otherwise.
  static const pageSize = 100;

  /// Hands [file] over under [requestId]. The same file again answers the same batch.
  Future<TakeOnStanding> stage(String workspaceId, TakeOnFile file, {required String requestId});

  /// Checks the next lines of [batchId]. Nothing is written.
  Future<TakeOnStanding> check(String workspaceId, String batchId);

  /// Writes the next accepted lines of [batchId].
  Future<TakeOnStanding> apply(String workspaceId, String batchId);

  /// Takes back what the next lines of [batchId] wrote. A record in use stops it: before the first line nothing of the
  /// file is changed, later the lines taken back so far stay so.
  Future<TakeOnTakenBack> undo(String workspaceId, String batchId);

  /// The files of the business the person may see, the newest first.
  Future<List<TakeOnBatch>> batches(String workspaceId);

  /// The next lines of [batchId] behind the line [after], at most [limit].
  Future<TakeOnPage> lines(
    String workspaceId,
    String batchId, {
    TakeOnFilter filter = TakeOnFilter.all,
    int after = 0,
    int limit = pageSize,
  });

  /// How many lines of [batchId] resemble a record that is there, or null when they could not be counted: no list waits
  /// for this number, so it never fails with it.
  Future<int?> remarked(String workspaceId, String batchId);

  /// Every line of [batchId], for a file to keep.
  Future<List<TakeOnRow>> allLines(String workspaceId, String batchId, {TakeOnFilter filter = TakeOnFilter.all});
}
