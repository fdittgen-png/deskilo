// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files a business brings, in memory, for the tests and the Demo. It keeps the rules a page can meet and no other
// one: the counts, 200 lines a call, a key brought before is known, a line repeated in the file is refused with the
// number of the other line, a line without its key is refused, and a second opening for an item in a place is refused.
// A file is taken back as the server does it, and the same file or another one with the same key brings the same records
// back. Whether a value is right, whether a record resembles another and who may bring what is the server's to say.
//
// With records behind it (the Demo's), a line is also refused when its name is missing, when another record has its VAT
// number or its supplier number, when its item or its place is unknown or has its opening already, and a record of the
// same name is remarked; every other value is accepted as it was typed.
import 'dart:async';

import '../../../core/codes/dk_code.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_in_use.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_repository.dart';

/// What the records of a business say about a line: why they refuse it, or null, and which of them it resembles.
typedef TakeOnJudgement = ({TakeOnLineRefusal? refusal, List<TakeOnRemark> remarks});

/// What became of a line that was to be written: the id of its record, or why there is none.
typedef TakeOnMade = ({String? recordId, TakeOnLineRefusal? refusal});

/// The records behind the files in memory. Without them a line is judged by what the files alone tell, and an added line
/// has an id and nothing else.
abstract interface class InMemoryTakeOnRecords {
  /// What the records of [workspaceId] say about [row], a line of [kind]. Nothing is written. [former] is the record a file
  /// made of the same key and took back, or null: it is no other record.
  Future<TakeOnJudgement> judge(String workspaceId, TakeOnKind kind, TakeOnRow row, {String? former});

  /// Makes the record of [row], a line of [kind], in [workspaceId], or brings [former] back with the values of the line. A
  /// refusal is an answer; anything else that goes wrong is thrown as a TakeOnFailure.
  Future<TakeOnMade> make(String workspaceId, TakeOnKind kind, TakeOnRow row, {String? former});

  /// What uses the records [ids] of [kind] in [workspaceId], by their id; a record nothing uses is left out.
  Future<Map<String, Set<TakeOnUse>>> uses(String workspaceId, TakeOnKind kind, Set<String> ids);

  /// Takes the record [id] of [kind] in [workspaceId] back. It is not deleted.
  Future<void> takeBack(String workspaceId, TakeOnKind kind, String id);
}

/// One file and its lines.
class _Kept {
  _Kept(this.id, this.file, this.rows, this.broughtAt);

  final String id;
  final TakeOnFile file;
  final List<TakeOnRow> rows;

  /// When its lines were taken in the last time.
  DateTime broughtAt;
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

  /// The records that were taken back, by the business, the kind and the key of their line.
  final _formers = <(String, TakeOnKind, String), String>{};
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
    } else if (kept.state.isTakenBack) {
      _refill(kept);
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
    await _nextOf(kept, _unwritten, (row) => _write(workspaceId, kept, row));
    kept.state = kept.rows.any(_unwritten) ? TakeOnState.applying : TakeOnState.applied;
    return _standing(kept);
  });

  @override
  Future<TakeOnTakenBack> undo(String workspaceId, String batchId) => _oneByOne(() async {
    final kept = _of(workspaceId, batchId);
    if (kept.state == TakeOnState.undone) return (standing: _standing(kept), inUse: null);
    if (kept.state == TakeOnState.staged && !kept.rows.any(_written)) {
      throw const TakeOnRefused(TakeOnRefusal.batchNothingWritten);
    }
    // the first call asks about the whole file, so that nothing is taken back when a line at its end is in use
    if (kept.state != TakeOnState.undoing) {
      final inUse = await _inUse(workspaceId, kept, kept.rows.where(_written));
      if (inUse != null) return (standing: _standing(kept), inUse: inUse);
    }
    final next = kept.rows.where(_written).take(linesPerCall).toList();
    final inUse = await _inUse(workspaceId, kept, next);
    if (inUse != null) {
      kept.state = TakeOnState.applying;
      return (standing: _standing(kept), inUse: inUse);
    }
    for (final row in next) {
      await _records?.takeBack(workspaceId, kept.file.kind, row.recordId!);
      kept.rows[kept.rows.indexOf(row)] = _unjudged(row);
      if (kept.file.kind != TakeOnKind.stock) _formers[(workspaceId, kept.file.kind, row.key)] = row.recordId!;
      _forget(workspaceId, row.recordId!);
    }
    kept.state = kept.rows.any(_written) ? TakeOnState.undoing : TakeOnState.undone;
    return (standing: _standing(kept), inUse: null);
  });

  /// What is in the way of taking [rows] of [kept] back, or null when nothing is.
  Future<TakeOnInUse?> _inUse(String workspaceId, _Kept kept, Iterable<TakeOnRow> rows) async {
    final ids = {for (final row in rows) row.recordId!};
    final uses = await _records?.uses(workspaceId, kept.file.kind, ids) ?? const {};
    final used = [
      for (final row in rows)
        if (uses[row.recordId] case final by? when by.isNotEmpty)
          TakeOnUsedRecord(line: row.line, key: row.key, recordId: row.recordId!, usedBy: by),
    ];
    return used.isEmpty ? null : TakeOnInUse(count: used.length, records: used.take(TakeOnInUse.most).toList());
  }

  /// Opens the lines of the other files that knew the record [id]: it is not there any more.
  void _forget(String workspaceId, String id) {
    for (final kept in _files[workspaceId]!) {
      for (final (i, row) in kept.rows.indexed) {
        if (row.verdict != TakeOnVerdict.known || row.recordId != id) continue;
        kept.rows[i] = _unjudged(row);
        if (kept.state == TakeOnState.applied) kept.state = TakeOnState.applying;
      }
    }
  }

  /// Takes the lines of [kept] in once more after it was taken back. A line whose record still stands stays as it is.
  void _refill(_Kept kept) {
    for (final (i, fresh) in _judged(kept.file).indexed) {
      if (kept.rows[i].recordId == null) kept.rows[i] = fresh;
    }
    kept
      ..state = TakeOnState.staged
      ..broughtAt = _now();
  }

  /// [row] without its verdict and its record.
  static TakeOnRow _unjudged(TakeOnRow row) => TakeOnRow(line: row.line, key: row.key, values: row.values);

  /// The record of the key of [row] that was taken back, or null.
  String? _former(String workspaceId, _Kept kept, TakeOnRow row) =>
      _formers[(workspaceId, kept.file.kind, row.key)];

  /// [row] with its record, or refused: by the verdict of today, or by the records at the last moment.
  Future<TakeOnRow> _write(String workspaceId, _Kept kept, TakeOnRow row) async {
    final judged = await _verdict(workspaceId, kept, row);
    if (judged.verdict != TakeOnVerdict.accepted) return judged;
    final former = _former(workspaceId, kept, row);
    final made =
        await _records?.make(workspaceId, kept.file.kind, judged, former: former) ??
        (recordId: former ?? _newId(), refusal: null);
    return made.refusal == null
        ? _with(judged, recordId: made.recordId, appliedAt: _now())
        : _with(judged, verdict: TakeOnVerdict.refused, refusal: made.refusal);
  }

  /// Runs [step] after the one before it: with records behind it a step takes time, and two at once would write a line
  /// twice.
  Future<T> _oneByOne<T>(Future<T> Function() step) async {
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
        waiting: kept.state == TakeOnState.applying || kept.state == TakeOnState.undoing
            ? kept.rows.where(_unwritten).length
            : null,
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

  static bool _written(TakeOnRow row) => row.verdict == TakeOnVerdict.accepted && row.recordId != null;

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
    final said = await _records?.judge(
      workspaceId,
      kept.file.kind,
      row,
      former: _former(workspaceId, kept, row),
    );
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

  /// The accepted items of [kept] that have no price: they come in as not for sale, as on the server.
  static TakeOnNotForSale _notForSale(_Kept kept) {
    final lines = [
      if (kept.file.kind == TakeOnKind.items)
        for (final row in kept.rows)
          if (row.verdict == TakeOnVerdict.accepted && row.values != null && (row.values?['price'] ?? '').trim().isEmpty)
            row.nameIn(TakeOnKind.items),
    ];
    return (count: lines.length, names: lines.take(3).toList());
  }

  static TakeOnStanding _standing(_Kept kept, {bool replayed = false}) => TakeOnStanding(
    batchId: kept.id,
    kind: kept.file.kind,
    fileName: kept.file.name,
    state: kept.state,
    counts: kept.counts,
    left: kept.counts.open,
    toWrite: kept.rows.where(_unwritten).length,
    written: kept.rows.where(_written).length,
    replayed: replayed,
    notForSale: _notForSale(kept),
  );
}
