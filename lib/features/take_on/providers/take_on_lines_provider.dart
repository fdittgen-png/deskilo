// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of one file as its page shows them, part after part.
import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_repository.dart';
import 'take_on_providers.dart';

/// The lines read so far.
class TakeOnLinesRead {
  /// The [rows] that pass [filter].
  const TakeOnLinesRead(
    this.filter, {
    this.rows = const [],
    this.more = false,
    this.reading = false,
    this.failure,
    this.remarked,
  });

  /// Which lines are shown.
  final TakeOnFilter filter;

  /// The lines, in the order of the person's own table.
  final List<TakeOnRow> rows;

  /// Whether lines follow after the last one here.
  final bool more;

  /// Whether a part is on its way.
  final bool reading;

  /// Why a part could not be read, or null; the lines before it stay.
  final TakeOnFailure? failure;

  /// How many lines of the whole file carry a note, or null while that is not known.
  final int? remarked;

  /// How many lines [filter] has in a file with [counts]; null when it is not known.
  int? countOf(TakeOnFilter filter, TakeOnCounts counts) => switch (filter) {
    TakeOnFilter.all => counts.rows,
    TakeOnFilter.accepted => counts.accepted,
    TakeOnFilter.refused => counts.refused,
    TakeOnFilter.known => counts.known,
    TakeOnFilter.remarked => remarked,
  };

  /// The same lines while a part is on its way.
  TakeOnLinesRead _waiting() => TakeOnLinesRead(filter, rows: rows, more: more, reading: true, remarked: remarked);
}

/// The lines of one file for its page. The page asks for them when the first check has ended.
final takeOnLinesProvider = NotifierProvider.autoDispose.family<TakeOnLines, TakeOnLinesRead, TakeOnFileId>(
  TakeOnLines.new,
);

/// Reads the lines of one file: the first hundred, more when the person asks, and all that were shown once more when a
/// step has ended.
class TakeOnLines extends Notifier<TakeOnLinesRead> {
  /// The lines of [file].
  TakeOnLines(this.file);

  /// Which file it is.
  final TakeOnFileId file;

  /// How many lines one call reads at most: the server cuts an answer at 1000.
  static const _atMost = 500;

  /// How often a part was asked for: the answer to an earlier question is of lines that are gone.
  int _asked = 0;

  /// Whether the part asked for last began at the first line; trying again does the same.
  bool _fromStart = true;

  @override
  TakeOnLinesRead build() {
    ref.listen(takeOnRunProvider(file), (before, now) {
      if ((before?.working ?? false) && !(now?.working ?? false)) _again();
    });
    final first = TakeOnLinesRead(_counts.refused > 0 ? TakeOnFilter.refused : TakeOnFilter.all, reading: true);
    unawaited(_read(first, fromStart: true));
    unawaited(_countRemarked());
    return first;
  }

  /// Where the file stands: what the run heard last, else what the list of files says.
  TakeOnCounts get _counts =>
      ref.read(takeOnRunProvider(file))?.standing?.counts ??
      ref.read(takeOnBatchesProvider(file.workspaceId)).value?.where((b) => b.id == file.batchId).firstOrNull?.counts ??
      const TakeOnCounts(rows: 0);

  /// Shows the lines that pass [filter].
  void show(TakeOnFilter filter) {
    if (filter == state.filter) return;
    state = TakeOnLinesRead(filter, reading: true, remarked: state.remarked);
    unawaited(_read(state, fromStart: true));
  }

  /// Reads the next part, or the one that could not be read once more.
  void more() {
    if (state.reading) return;
    final fromStart = _fromStart && state.failure != null;
    state = state._waiting();
    unawaited(_read(state, fromStart: fromStart));
  }

  /// Reads again what is shown, after a step has changed it. A choice that has no lines any more gives way to all.
  void _again() {
    final kept = state.countOf(state.filter, _counts) != 0;
    state = kept ? state._waiting() : TakeOnLinesRead(TakeOnFilter.all, reading: true, remarked: state.remarked);
    unawaited(_read(state, fromStart: true));
    unawaited(_countRemarked());
  }

  /// Reads the part behind [shown], or everything [shown] holds once more [fromStart]. What is there stays until the
  /// answer comes, and also when none comes.
  Future<void> _read(TakeOnLinesRead shown, {required bool fromStart}) async {
    final asked = ++_asked;
    _fromStart = fromStart;
    final rows = [if (!fromStart) ...shown.rows];
    final want = max(shown.rows.length, rows.length + TakeOnRepository.pageSize);
    final repository = ref.read(takeOnRepositoryProvider);
    try {
      var more = true;
      while (more && rows.length < want) {
        final page = await repository.lines(
          file.workspaceId,
          file.batchId,
          filter: shown.filter,
          after: rows.lastOrNull?.line ?? 0,
          limit: min(want - rows.length, _atMost),
        );
        if (!ref.mounted || asked != _asked) return;
        rows.addAll(page.rows);
        more = page.more;
      }
      state = TakeOnLinesRead(shown.filter, rows: rows, more: more, remarked: state.remarked);
    } on TakeOnFailure catch (failure, stack) {
      TraceLogger.instance.warn('take_on', 'a part of the lines was not read', error: failure, stackTrace: stack);
      if (!ref.mounted || asked != _asked) return;
      state = TakeOnLinesRead(
        shown.filter,
        rows: shown.rows,
        more: shown.more,
        failure: failure,
        remarked: state.remarked,
      );
    }
  }

  /// Counts the lines with a note. No other answer says it, and the lines do not wait for it.
  Future<void> _countRemarked() async {
    final count = await ref.read(takeOnRepositoryProvider).remarked(file.workspaceId, file.batchId);
    if (!ref.mounted || count == null) return;
    final now = state;
    state = TakeOnLinesRead(
      now.filter,
      rows: now.rows,
      more: now.more,
      reading: now.reading,
      failure: now.failure,
      remarked: count,
    );
    if (count == 0 && now.filter == TakeOnFilter.remarked) show(TakeOnFilter.all);
  }
}
