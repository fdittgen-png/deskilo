// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/app_failure_from.dart';
import '../../../core/data/enum_wire.dart';
import '../../../core/data/paged_fetch.dart';
import '../../../core/failure/app_failure.dart' show isReportableFailure;
import '../../../core/trace/trace_logger.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_in_use.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_repository.dart';
import 'take_on_refusals.dart';

/// The files a business brings, on its server.
class SupabaseTakeOnRepository implements TakeOnRepository {
  /// The files behind [_client].
  const SupabaseTakeOnRepository(this._client);

  final SupabaseClient _client;

  static const _area = 'take_on';
  static const _batchColumns = 'id, kind, file_name, state, counts, brought_at, emptied_at';
  static const _rowColumns = 'line, key, data, verdict, refusal, remarks, record_id, applied_at';

  @override
  Future<TakeOnStanding> stage(String workspaceId, TakeOnFile file, {required String requestId}) =>
      _call('take_on_stage_v1', {
        'p_workspace': workspaceId,
        'p_request_id': requestId,
        'p_kind': file.kind.wire,
        'p_file_name': file.name,
        'p_sha256': file.sha256,
        'p_rows': [for (final line in file.lines) line.toRow()],
      });

  @override
  Future<TakeOnStanding> check(String workspaceId, String batchId) =>
      _call('take_on_check_v1', {'p_workspace': workspaceId, 'p_batch': batchId});

  @override
  Future<TakeOnStanding> apply(String workspaceId, String batchId) =>
      _call('take_on_apply_v1', {'p_workspace': workspaceId, 'p_batch': batchId});

  @override
  Future<TakeOnTakenBack> undo(String workspaceId, String batchId) =>
      _answered('take_on_undo_v1', {'p_workspace': workspaceId, 'p_batch': batchId}, (answer) {
        final count = answer.integer('in_use_count');
        final records = [for (final record in answer.requiredList('in_use')) _used(record)];
        return (standing: _standing(answer), inUse: count == 0 ? null : TakeOnInUse(count: count, records: records));
      });

  /// One record that is in the way.
  static TakeOnUsedRecord _used(Object? raw) {
    final record = JsonReader.of(raw, context: 'take_on_undo_v1.in_use');
    return TakeOnUsedRecord(
      line: record.integer('line'),
      key: record.string('key'),
      recordId: record.string('record_id'),
      usedBy: {
        for (final word in record.strings('used_by')) enumOr(TakeOnUse.values, word, TakeOnUse.unknown, area: _area),
      },
    );
  }

  @override
  Future<List<TakeOnBatch>> batches(String workspaceId) => _guard('take_on_batches', () async {
    final rows = await fetchAllPages(
      table: 'take_on_batches',
      build: () => _client
          .from('take_on_batches')
          .select(_batchColumns)
          .eq('workspace_id', workspaceId)
          .order('brought_at', ascending: false)
          .order('id', ascending: true),
    );
    return Future.wait([
      for (final row in rows) _batch(workspaceId, JsonReader.of(row, context: 'take_on_batches')),
    ]);
  });

  /// How many accepted lines of [batchId] are not written yet, or null when they could not be counted: the list of files
  /// is worth more than this number, so it never fails with it.
  Future<int?> _waiting(String workspaceId, String batchId) async {
    try {
      return await _client
          .from('take_on_rows')
          .count()
          .eq('workspace_id', workspaceId)
          .eq('batch_id', batchId)
          .eq('verdict', TakeOnVerdict.accepted.name)
          .isFilter('record_id', null);
    } on Object catch (error, stack) {
      TraceLogger.instance.warn(_area, 'the waiting lines were not counted', error: error, stackTrace: stack);
      return null;
    }
  }

  @override
  Future<int?> remarked(String workspaceId, String batchId) async {
    try {
      return await _client
          .from('take_on_rows')
          .count()
          .eq('workspace_id', workspaceId)
          .eq('batch_id', batchId)
          .neq('remarks', '[]');
    } on Object catch (error, stack) {
      TraceLogger.instance.warn(_area, 'the lines with a remark were not counted', error: error, stackTrace: stack);
      return null;
    }
  }

  @override
  Future<TakeOnPage> lines(
    String workspaceId,
    String batchId, {
    TakeOnFilter filter = TakeOnFilter.all,
    int after = 0,
    int limit = TakeOnRepository.pageSize,
  }) => _guard('take_on_rows', () async {
    // one line more than asked for tells whether another page follows
    final rows = await _filtered(
      _client.from('take_on_rows').select(_rowColumns).eq('workspace_id', workspaceId).eq('batch_id', batchId),
      filter,
    ).gt('line', after).order('line', ascending: true).limit(limit + 1);
    return TakeOnPage([for (final row in rows.take(limit)) _row(row)], more: rows.length > limit);
  });

  @override
  Future<List<TakeOnRow>> allLines(String workspaceId, String batchId, {TakeOnFilter filter = TakeOnFilter.all}) =>
      _guard('take_on_rows', () async {
        final rows = await fetchAllPages(
          table: 'take_on_rows',
          build: () => _filtered(
            _client.from('take_on_rows').select(_rowColumns).eq('workspace_id', workspaceId).eq('batch_id', batchId),
            filter,
          ).order('line', ascending: true),
        );
        return [for (final row in rows) _row(row)];
      });

  /// The ones of [rows] that pass [filter]. Each read bounds itself.
  static PostgrestFilterBuilder<PostgrestList> _filtered(
    PostgrestFilterBuilder<PostgrestList> rows,
    TakeOnFilter filter,
  ) {
    return switch (filter) {
      TakeOnFilter.all => rows,
      TakeOnFilter.remarked => rows.neq('remarks', '[]'),
      TakeOnFilter.accepted => rows.eq('verdict', TakeOnVerdict.accepted.name),
      TakeOnFilter.refused => rows.eq('verdict', TakeOnVerdict.refused.name),
      TakeOnFilter.known => rows.eq('verdict', TakeOnVerdict.known.name),
    };
  }

  /// Calls [fn] with [params] and reads where the server stands with the file.
  Future<TakeOnStanding> _call(String fn, Map<String, Object?> params) => _answered(fn, params, _standing);

  /// Calls [fn] with [params] and gives what [read] makes of the answer.
  Future<T> _answered<T>(String fn, Map<String, Object?> params, T Function(JsonReader answer) read) =>
      _guard(fn, () async => read(JsonReader.of(await _client.rpc<Object?>(fn, params: params), context: fn)));

  /// Where the server stands with the file, as every call about it [answer]s.
  static TakeOnStanding _standing(JsonReader answer) => TakeOnStanding(
    batchId: answer.string('batch_id'),
    kind: _kind(answer),
    fileName: answer.string('file_name'),
    state: _state(answer),
    counts: _counts(answer),
    left: answer.integer('left'),
    toWrite: answer.integer('to_write'),
    written: answer.integer('written'),
    replayed: answer.isTrue('replayed'),
    notForSale: _notForSale(answer),
  );

  /// The lines without a price in [answer]; none for another kind of file and from an older server.
  static TakeOnNotForSale _notForSale(JsonReader answer) {
    final said = answer.objectOrAbsent('not_for_sale');
    return (count: said.intOrAbsent('count') ?? 0, names: [for (final name in said.listOrAbsent('names')) '$name']);
  }

  /// Runs [work]; whatever it meets is logged once and thrown as its typed failure. A refusal and a lost connection
  /// are answers and only warned of.
  Future<T> _guard<T>(String what, Future<T> Function() work) async {
    try {
      return await work();
    } on Object catch (error, stack) {
      final level = isReportableFailure(appFailureFrom(error)) ? TraceLevel.error : TraceLevel.warn;
      TraceLogger.instance.log(level, _area, '$what failed', error: error, stackTrace: stack);
      Error.throwWithStackTrace(takeOnFailureFrom(error), stack);
    }
  }

  /// The file [row] tells of. Only one whose adding or taking back stopped is asked for the lines
  /// that wait.
  Future<TakeOnBatch> _batch(String workspaceId, JsonReader row) async {
    final id = row.string('id');
    final state = _state(row);
    return TakeOnBatch(
      id: id,
      kind: _kind(row),
      fileName: row.string('file_name'),
      state: state,
      counts: _counts(row),
      broughtAt: row.dateTime('brought_at'),
      emptiedAt: row.dateTimeOrNull('emptied_at'),
      waiting: state == TakeOnState.applying || state == TakeOnState.undoing ? await _waiting(workspaceId, id) : null,
    );
  }

  /// The kind [json] names. A kind of a newer server has no columns here, so it is null and said in the trace.
  static TakeOnKind? _kind(JsonReader json) {
    final name = json.string('kind');
    final kind = TakeOnKind.values.where((k) => k.wire == name).firstOrNull;
    if (kind == null) TraceLogger.instance.warn(_area, 'a file of an unknown kind: $name');
    return kind;
  }

  static TakeOnState _state(JsonReader json) =>
      enumOr(TakeOnState.values, json.string('state'), TakeOnState.unknown, area: _area);

  /// The counts in [json]. A file that was only just handed over has none in the list yet.
  static TakeOnCounts _counts(JsonReader json) {
    final counts = json.objectOrAbsent('counts');
    return TakeOnCounts(
      rows: counts.intOrAbsent('rows') ?? 0,
      accepted: counts.intOrAbsent('accepted') ?? 0,
      refused: counts.intOrAbsent('refused') ?? 0,
      known: counts.intOrAbsent('known') ?? 0,
    );
  }

  static TakeOnRow _row(Map<String, Object?> raw) {
    final row = JsonReader.of(raw, context: 'take_on_rows');
    final data = row.objectOrNull('data');
    final verdict = row.stringOrNull('verdict');
    final refusal = row.objectOrNull('refusal');
    return TakeOnRow(
      line: row.integer('line'),
      key: row.string('key'),
      values: data == null ? null : {for (final MapEntry(:key, :value) in data.json.entries) key: '$value'},
      verdict: verdict == null ? null : enumOr(TakeOnVerdict.values, verdict, TakeOnVerdict.unknown, area: _area),
      refusal: refusal == null
          ? null
          : TakeOnLineRefusal(
              code: refusal.stringOr('code'),
              field: refusal.stringOrNull('field'),
              reason: refusal.stringOrNull('reason'),
              otherLine: refusal.intOrNull('line'),
              message: refusal.stringOrNull('message'),
            ),
      remarks: [for (final remark in row.listOrAbsent('remarks')) _remark(remark)],
      recordId: row.stringOrNull('record_id'),
      appliedAt: row.dateTimeOrNull('applied_at'),
    );
  }

  static TakeOnRemark _remark(Object? raw) {
    final remark = JsonReader.of(raw, context: 'take_on_rows.remarks');
    return (
      alike: enumOr(TakeOnAlike.values, remark.string('alike'), TakeOnAlike.unknown, area: _area),
      recordId: remark.string('record_id'),
    );
  }
}
