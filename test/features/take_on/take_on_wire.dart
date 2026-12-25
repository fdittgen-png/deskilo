// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server in memory for the tests of a file on its way: it can lose the connection and hold an answer back.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_in_use.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_repository.dart';
import 'package:deskilo/features/take_on/presentation/take_on_file_screen.dart';
import 'package:deskilo/features/take_on/presentation/take_on_screen.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// A file of [rows] customers, whose line 7 repeats the key of line 2.
TakeOnFile customersFile(int rows, {String name = 'a.xlsx', String sha = 'a', int from = 1}) => TakeOnFile(
  kind: TakeOnKind.customers,
  name: name,
  sha256: sha * 64,
  lines: [
    for (var i = 0; i < rows; i++)
      TakeOnLine(i + 2, {'key': i == 5 ? 'C$from' : 'C${from + i}', 'company': 'Company $i'}),
  ],
);

/// A file of [rows] suppliers, S1 in line 2 and so on.
TakeOnFile suppliersFile(int rows, {String name = 's.xlsx', String sha = 's'}) => TakeOnFile(
  kind: TakeOnKind.suppliers,
  name: name,
  sha256: sha * 64,
  lines: [
    for (var i = 1; i <= rows; i++) TakeOnLine(i + 1, {'key': 'S$i', 'name': 'Supplier $i'}),
  ],
);

/// The records behind a server in memory: which stand, what uses them, and how often each was made and taken back.
class KeptRecords implements InMemoryTakeOnRecords {
  /// The keys of the lines something uses, with what it is.
  final used = <String, Set<TakeOnUse>>{};

  /// The id of the record of every key, and the ones that stand.
  final ids = <String, String>{};
  final standing = <String>{};

  /// The ids in the order they were taken back.
  final takenBack = <String>[];

  @override
  Future<TakeOnJudgement> judge(String workspaceId, TakeOnKind kind, TakeOnRow row, {String? former}) async =>
      (refusal: null, remarks: const <TakeOnRemark>[]);

  @override
  Future<TakeOnMade> make(String workspaceId, TakeOnKind kind, TakeOnRow row, {String? former}) async {
    final id = former ?? 'record-${ids.length + 1}';
    ids[row.key] = id;
    standing.add(id);
    return (recordId: id, refusal: null);
  }

  @override
  Future<Map<String, Set<TakeOnUse>>> uses(String workspaceId, TakeOnKind kind, Set<String> ids) async => {
    for (final MapEntry(:key, :value) in used.entries)
      if (this.ids[key] case final id? when ids.contains(id)) id: value,
  };

  @override
  Future<void> takeBack(String workspaceId, TakeOnKind kind, String id) async {
    takenBack.add(id);
    standing.remove(id);
  }
}

/// A server that loses the connection at the calls named, after or before it did its work, and hears what is called.
class TakeOnWire extends InMemoryTakeOnRepository {
  /// Loses the connection at the calls [losesAt].
  TakeOnWire({this.losesAt = const {}, this.answerOnly = true, super.records});

  /// The calls that fail, counted from 1 over the whole life of the server.
  Set<int> losesAt;

  /// Whether only the answer is lost: the server has done its work.
  final bool answerOnly;

  /// What the next call answers instead of its own answer.
  TakeOnFailure? refuses;

  /// What an answer waits for, or null.
  Completer<void>? gate;

  /// Every call, in order.
  final calls = <String>[];

  /// The request ids the files came under.
  final requestIds = <String>[];

  /// The calls on their way now, and the most there ever were.
  int now = 0;
  int most = 0;

  Future<T> _over<T>(String what, Future<T> Function() work) async {
    calls.add(what);
    final lost = losesAt.contains(calls.length);
    if (++now > most) most = now;
    try {
      await (gate?.future ?? Future<void>.delayed(Duration.zero));
      if (refuses case final refused?) {
        refuses = null;
        throw refused;
      }
      if (lost && !answerOnly) throw const TakeOnNotReached(TransportFailure('gone'));
      final answer = await work();
      if (lost) throw const TakeOnNotReached(TransportFailure('gone'));
      return answer;
    } finally {
      now--;
    }
  }

  @override
  Future<TakeOnStanding> stage(String workspaceId, TakeOnFile file, {required String requestId}) {
    requestIds.add(requestId);
    return _over('stage', () => super.stage(workspaceId, file, requestId: requestId));
  }

  @override
  Future<TakeOnStanding> check(String workspaceId, String batchId) =>
      _over('check', () => super.check(workspaceId, batchId));

  @override
  Future<TakeOnStanding> apply(String workspaceId, String batchId) =>
      _over('apply', () => super.apply(workspaceId, batchId));

  @override
  Future<TakeOnTakenBack> undo(String workspaceId, String batchId) =>
      _over('undo', () => super.undo(workspaceId, batchId));

  /// The ids of the records the first file of [workspaceId] made.
  Future<List<String?>> records(String workspaceId) async {
    final file = (await batches(workspaceId)).last;
    return [for (final row in await allLines(workspaceId, file.id, filter: TakeOnFilter.accepted)) row.recordId];
  }
}

/// The line of a customer called [company]; [other] is the row that has the same number already.
TakeOnRow customerRow(int line, String company, {int? other, List<TakeOnRemark> remarks = const [], String? recordId}) =>
    TakeOnRow(
      line: line,
      key: '${1000 + line}',
      values: {'key': '${1000 + line}', 'company': company},
      verdict: other == null ? TakeOnVerdict.accepted : TakeOnVerdict.refused,
      refusal: other == null
          ? null
          : TakeOnLineRefusal(code: DkCode.dkg11, field: 'key', reason: 'repeated', otherLine: other),
      remarks: remarks,
      recordId: recordId,
    );

/// A server that holds one file 'b' with [rows], and hears which lines are asked for.
class KeptFile extends TakeOnWire {
  KeptFile(this.rows, {this.kind = TakeOnKind.customers, this.emptiedAt});

  List<TakeOnRow> rows;
  final TakeOnKind? kind;
  final DateTime? emptiedAt;

  /// The parts asked for: which lines, behind which one, and how many.
  final asked = <(TakeOnFilter, int, int)>[];

  /// What reading a part, reading every line and counting the notes answer instead.
  TakeOnFailure? partFails;
  TakeOnFailure? allFails;
  bool uncounted = false;

  TakeOnState get _state => rows.any((r) => r.verdict == TakeOnVerdict.accepted && r.recordId != null)
      ? TakeOnState.applied
      : TakeOnState.staged;

  TakeOnCounts get _counts => TakeOnCounts(
    rows: rows.length,
    accepted: rows.where(TakeOnFilter.accepted.holds).length,
    refused: rows.where(TakeOnFilter.refused.holds).length,
    known: rows.where(TakeOnFilter.known.holds).length,
  );

  /// Answers after [gate], as a server on its way.
  Future<TakeOnStanding> _answer(String what) async {
    calls.add(what);
    await (gate?.future ?? Future<void>.delayed(Duration.zero));
    if (what == 'apply') {
      rows = [
        for (final row in rows)
          if (row.verdict == TakeOnVerdict.accepted)
            customerRow(row.line, row.values!['company']!, recordId: 'r${row.line}')
          else
            row,
      ];
    }
    return TakeOnStanding(
      batchId: 'b',
      kind: kind,
      fileName: 'customers.xlsx',
      state: _state,
      counts: _counts,
      left: 0,
      toWrite: _state == TakeOnState.applied ? 0 : _counts.accepted,
      written: _state == TakeOnState.applied ? _counts.accepted : 0,
    );
  }

  @override
  Future<TakeOnStanding> check(String workspaceId, String batchId) => _answer('check');

  @override
  Future<TakeOnStanding> apply(String workspaceId, String batchId) => _answer('apply');

  @override
  Future<List<TakeOnBatch>> batches(String workspaceId) async => [
    TakeOnBatch(
      id: 'b',
      kind: kind,
      fileName: 'customers.xlsx',
      state: _state,
      counts: _counts,
      emptiedAt: emptiedAt,
      broughtAt: DateTime.utc(2026, 12, 20, 9),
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
    asked.add((filter, after, limit));
    if (partFails case final failure?) throw failure;
    final behind = rows.where((r) => filter.holds(r) && r.line > after);
    return TakeOnPage(behind.take(limit).toList(), more: behind.length > limit);
  }

  @override
  Future<List<TakeOnRow>> allLines(
    String workspaceId,
    String batchId, {
    TakeOnFilter filter = TakeOnFilter.all,
  }) async => allFails == null ? rows.where(filter.holds).toList() : throw allFails!;

  @override
  Future<int?> remarked(String workspaceId, String batchId) async =>
      uncounted ? null : rows.where(TakeOnFilter.remarked.holds).length;
}

/// The two pages of the feature under their addresses, with a page of customers and one for an unknown file.
GoRouter takeOnRouter({String at = Routes.takeOn}) => GoRouter(
  initialLocation: at,
  routes: [
    GoRoute(path: Routes.takeOn, builder: (_, _) => const TakeOnScreen()),
    GoRoute(
      path: '${Routes.takeOn}/:id',
      builder: (_, state) => TakeOnFileScreen(
        key: ValueKey(state.pathParameters['id']),
        fileId: state.pathParameters['id']!,
        missing: const Text('no such file'),
      ),
    ),
    GoRoute(
      path: '${Routes.moneySuppliers}/:id',
      builder: (_, state) => Text('supplier ${state.pathParameters['id']}'),
    ),
    GoRoute(
      path: Routes.moneyCustomers,
      builder: (_, state) => switch (state.uri.queryParameters.values.firstOrNull) {
        null => const Text('the customers'),
        final id => Text('customer $id'),
      },
    ),
  ],
);
