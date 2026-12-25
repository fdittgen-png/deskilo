// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server in memory for the tests of a file on its way: it can lose the connection and hold an answer back.
import 'dart:async';

import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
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

/// A server that loses the connection at the calls named, after or before it did its work, and hears what is called.
class TakeOnWire extends InMemoryTakeOnRepository {
  /// Loses the connection at the calls [losesAt].
  TakeOnWire({this.losesAt = const {}, this.answerOnly = true});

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

  Future<TakeOnStanding> _over(String what, Future<TakeOnStanding> Function() work) async {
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

  /// The ids of the records the first file of [workspaceId] made.
  Future<List<String?>> records(String workspaceId) async {
    final file = (await batches(workspaceId)).last;
    return [for (final row in await allLines(workspaceId, file.id, filter: TakeOnFilter.accepted)) row.recordId];
  }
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
    GoRoute(path: Routes.moneyCustomers, builder: (_, _) => const Text('the customers')),
  ],
);
