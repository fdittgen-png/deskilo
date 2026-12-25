// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files a business brings, in memory, for the tests and the Demo. It keeps the rules a page can meet and no other
// one: the counts, 200 lines a call, a key brought before is known, a line repeated in the file is refused with the
// number of the other line, a line without its key is refused, and a second opening for an item in a place is refused.
// Whether a value is right, whether a record resembles another and who may bring what is the server's to say.
//
// With records behind it (the Demo's), a line is also refused when its name is missing, when another record has its VAT
// number or its supplier number, when its item or its place is unknown or has its opening already, and a record of the
// same name is remarked; every other value is accepted as it was typed.
import 'dart:async';

import '../../../core/codes/dk_code.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_repository.dart';

/// What the records of a business say about a line: why they refuse it, or null, and which of them it resembles.
typedef TakeOnJudgement = ({TakeOnLineRefusal? refusal, List<TakeOnRemark> remarks});

/// What became of a line that was to be written: the id of its record, or why there is none.
typedef TakeOnMade = ({String? recordId, TakeOnLineRefusal? refusal});

/// The records behind the files in memory. Without them a line is judged by what the files alone tell, and an added line
/// has an id and nothing else.
abstract interface class InMemoryTakeOnRecords {
  /// What the records of [workspaceId] say about [row], a line of [kind]. Nothing is written.
  Future<TakeOnJudgement> judge(String workspaceId, TakeOnKind kind, TakeOnRow row);

  /// Makes the record of [row], a line of [kind], in [workspaceId]. A refusal is an answer; anything else that goes
  /// wrong is thrown as a TakeOnFailure.
  Future<TakeOnMade> make(String workspaceId, TakeOnKind kind, TakeOnRow row);
}

/// One file and its lines.
class _Kept {
  _Kept(this.id, this.file, this.rows, this.broughtAt);

  final String id;
  final TakeOnFile file;
  final List<TakeOnRow> rows;
  final DateTime broughtAt;
  TakeOnState state = TakeOnState.staged;

  int _count(TakeOnVerdict verdict) => rows.where((r) => r.verdict == verdict).length;

  TakeOnCounts get counts => TakeOnCounts(
    rows: rows.length,
    accepted: _count(TakeOnVerdict.accepted),
    refused: _count(TakeOnVerdict.refused),
    known: _count(TakeOnVerdict.known),
  );
}

/// The files of every business, in memory.
class InMemoryTakeOnRepository implements TakeOnRepository {
  /// Nothing is brought yet. [openings] are the items and places that have an opening already, [now] is the clock and
  /// [records] is what the lines are judged by and become.
  InMemoryTakeOnRepository({this.openings = const {}, this._records, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// The openings made by hand: the key of an item and the code of a place.
  final Set<(String item, String place)> openings;
  final DateTime Function() _now;

  /// The records behind the files, or null when there are none.
  final InMemoryTakeOnRecords? _records;

  /// How many lines one call takes.
  static const linesPerCall = 200;

  final _files = <String, List<_Kept>>{};
  final _requests = <(String, String), _Kept>{};
  int _made = 0;

  /// Ends with the step that runs now; null while none does.
  Future<void>? _running;

  /// Puts [file] among the files of [workspaceId], brought at [broughtAt] and added then: [made] names the record of
  /// each line by its key. A line that repeats a key is refused as in any file.
  void stand(String workspaceId, TakeOnFile file, {required DateTime broughtAt, required Map<String, String> made}) {
    final rows = [
      for (final row in _judged(file))
        if (row.verdict == null)
          _with(row, verdict: TakeOnVerdict.accepted, recordId: made[row.key], appliedAt: broughtAt)
        else
          row,
    ];
    _files.putIfAbsent(workspaceId, () => []).add(_Kept(_newId(), file, rows, broughtAt)..state = TakeOnState.applied);
  }

  @override
  Future<TakeOnStanding> stage(String workspaceId, TakeOnFile file, {required String requestId}) async {
    final answered = _requests[(workspaceId, requestId)];
    if (answered != null) return _standing(answered, replayed: true);
    if (file.lines.isEmpty) throw const TakeOnRefused(TakeOnRefusal.rowsEmpty);
    final files = _files.putIfAbsent(workspaceId, () => []);
    var kept = files.where((k) => k.file.kind == file.kind && k.file.sha256 == file.sha256).firstOrNull;
    if (kept == null) {
      kept = _Kept(_newId(), file, _judged(file), _now());
      files.add(kept);
    }
    _requests[(workspaceId, requestId)] = kept;
    return _standing(kept);
  }

  @override
  Future<TakeOnStanding> check(String workspaceId, String batchId) => _oneByOne(() async {
    final kept = _of(workspaceId, batchId);
    await _nextOf(kept, (row) => row.verdict == null, (row) => _verdict(workspaceId, kept, row));
    return _standing(kept);
  });

  @override
  Future<TakeOnStanding> apply(String workspaceId, String batchId) => _oneByOne(() async {
    final kept = _of(workspaceId, batchId);
    if (kept.counts.open > 0) throw const TakeOnRefused(TakeOnRefusal.batchUnchecked);
    await _nextOf(kept, _unwritten, (row) => _written(workspaceId, kept, row));
    kept.state = kept.rows.any(_unwritten) ? TakeOnState.applying : TakeOnState.applied;
    return _standing(kept);
  });

  /// [row] with its record, or refused: by the verdict of today, or by the records at the last moment.
  Future<TakeOnRow> _written(String workspaceId, _Kept kept, TakeOnRow row) async {
    final judged = await _verdict(workspaceId, kept, row);
    if (judged.verdict != TakeOnVerdict.accepted) return judged;
    final made = await _records?.make(workspaceId, kept.file.kind, judged) ?? (recordId: _newId(), refusal: null);
    return made.refusal == null
        ? _with(judged, recordId: made.recordId, appliedAt: _now())
        : _with(judged, verdict: TakeOnVerdict.refused, refusal: made.refusal);
  }

  /// Runs [step] after the one before it: with records behind it a step takes time, and two at once would write a line
  /// twice.
  Future<TakeOnStanding> _oneByOne(Future<TakeOnStanding> Function() step) async {
    while (_running != null) {
      await _running;
    }
    final done = Completer<void>();
    _running = done.future;
    try {
      return await step();
    } finally {
      _running = null;
      done.complete();
    }
  }

  @override
  Future<List<TakeOnBatch>> batches(String workspaceId) async => [
    for (final kept in (_files[workspaceId] ?? const <_Kept>[]).reversed)
      TakeOnBatch(
        id: kept.id,
        kind: kept.file.kind,
        fileName: kept.file.name,
        state: kept.state,
        counts: kept.counts,
        broughtAt: kept.broughtAt,
        waiting: kept.state == TakeOnState.applying ? kept.rows.where(_unwritten).length : null,
      ),
  ];

  @override
  Future<TakeOnPage> lines(
    String workspaceId,
    String batchId, {
    TakeOnFilter filter = TakeOnFilter.all,
    int after = 0,
    int limit = TakeOnRepository.pageSize,
  }) async {
    final behind = [
      for (final row in await allLines(workspaceId, batchId, filter: filter))
        if (row.line > after) row,
    ];
    return TakeOnPage(behind.take(limit).toList(), more: behind.length > limit);
  }

  @override
  Future<List<TakeOnRow>> allLines(
    String workspaceId,
    String batchId, {
    TakeOnFilter filter = TakeOnFilter.all,
  }) async => [
    for (final row in _of(workspaceId, batchId).rows)
      if (filter.holds(row)) row,
  ];

  @override
  Future<int?> remarked(String workspaceId, String batchId) async => _files[workspaceId]
      ?.where((k) => k.id == batchId)
      .firstOrNull
      ?.rows
      .where(TakeOnFilter.remarked.holds)
      .length;

  String _newId() => '00000000-0000-4000-8000-${'${++_made}'.padLeft(12, '0')}';

  static bool _unwritten(TakeOnRow row) => row.verdict == TakeOnVerdict.accepted && row.recordId == null;

  _Kept _of(String workspaceId, String batchId) =>
      _files[workspaceId]?.where((k) => k.id == batchId).firstOrNull ??
      (throw const TakeOnRefused(TakeOnRefusal.batchUnknown));

  /// Puts what [judge] says in the place of the next lines [open] names.
  static Future<void> _nextOf(
    _Kept kept,
    bool Function(TakeOnRow) open,
    Future<TakeOnRow> Function(TakeOnRow) judge,
  ) async {
    var taken = 0;
    for (var i = 0; i < kept.rows.length && taken < linesPerCall; i++) {
      if (!open(kept.rows[i])) continue;
      kept.rows[i] = await judge(kept.rows[i]);
      taken++;
    }
  }

  /// The lines of [file] with what the file alone tells: a missing and a repeated key.
  static List<TakeOnRow> _judged(TakeOnFile file) {
    final first = <String, int>{};
    return [
      for (final line in file.lines)
        () {
          final name = (line.values[file.kind.keyColumn] ?? '').trim();
          final place = (line.values['place'] ?? '').trim();
          final key = file.kind == TakeOnKind.stock && name.isNotEmpty ? TakeOnRow.stockKey(name, place) : name;
          final other = first.putIfAbsent(key, () => line.row);
          final reason = name.isEmpty ? 'missing' : (other == line.row ? null : 'repeated');
          return TakeOnRow(
            line: line.row,
            key: key,
            values: line.values,
            verdict: reason == null ? null : TakeOnVerdict.refused,
            refusal: reason == null
                ? null
                : _refusal(file.kind.keyColumn, reason, otherLine: name.isEmpty ? null : other),
          );
        }(),
    ];
  }

  /// [row] with the verdict of today: known by its key, refused as a second opening or by the records, or accepted.
  Future<TakeOnRow> _verdict(String workspaceId, _Kept kept, TakeOnRow row) async {
    final before = [
      for (final other in _files[workspaceId]!)
        if (other != kept && other.file.kind == kept.file.kind)
          for (final brought in other.rows)
            if (brought.key == row.key && brought.verdict == TakeOnVerdict.accepted) ?brought.recordId,
    ].lastOrNull;
    if (before != null) return _with(row, verdict: TakeOnVerdict.known, recordId: before);
    final values = row.values ?? const {};
    if (kept.file.kind == TakeOnKind.stock && openings.contains((values['item'], values['place']))) {
      return _with(row, verdict: TakeOnVerdict.refused, refusal: _refusal('place', 'opening_exists'));
    }
    final said = await _records?.judge(workspaceId, kept.file.kind, row);
    return _with(
      row,
      verdict: said?.refusal == null ? TakeOnVerdict.accepted : TakeOnVerdict.refused,
      refusal: said?.refusal,
      remarks: said?.remarks,
    );
  }

  static TakeOnLineRefusal _refusal(String field, String reason, {int? otherLine}) =>
      TakeOnLineRefusal(code: DkCode.dkg11, field: field, reason: reason, otherLine: otherLine);

  static TakeOnRow _with(
    TakeOnRow row, {
    TakeOnVerdict? verdict,
    TakeOnLineRefusal? refusal,
    String? recordId,
    DateTime? appliedAt,
    List<TakeOnRemark>? remarks,
  }) => TakeOnRow(
    line: row.line,
    key: row.key,
    values: row.values,
    verdict: verdict ?? row.verdict,
    refusal: refusal,
    remarks: remarks ?? row.remarks,
    recordId: recordId,
    appliedAt: appliedAt,
  );

  static TakeOnStanding _standing(_Kept kept, {bool replayed = false}) => TakeOnStanding(
    batchId: kept.id,
    kind: kept.file.kind,
    fileName: kept.file.name,
    state: kept.state,
    counts: kept.counts,
    left: kept.counts.open,
    toWrite: kept.rows.where(_unwritten).length,
    written: kept.rows.where((r) => r.verdict == TakeOnVerdict.accepted && r.recordId != null).length,
    replayed: replayed,
  );
}
