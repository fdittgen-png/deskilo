// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4941 -- the reconnect report, session by session: each session's missing numbers and answers stay its own (two sessions each
// have a sale 1), a session whose send fails never takes the others' answers with it, what was answered survives a restart until it
// is read, and only the sales of the batch sent are taken as answered (a partial, empty or unrelated answer loses no sale and never
// loops).
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/offline_store_faults.dart';

/// Answers each session as the test says: what it refuses, the gaps it names, a failure, or an answer of its own making.
class _Port implements TillOfflinePort {
  final Map<String, Set<int>> refuse = {};
  final Map<String, List<int>> gaps = {};
  final Map<String, Exception> fail = {};
  OfflineSyncAnswer Function(List<OfflineSale> sales)? answer;
  int calls = 0;

  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince, required List<OfflineSale> sales, required int minorDigits}) async {
    calls++;
    if (fail[sessionId] case final e?) throw e;
    if (answer case final a?) return a(sales);
    final refused = refuse[sessionId] ?? const <int>{};
    return OfflineSyncAnswer(
      results: [for (final s in sales) _result(s, accepted: !refused.contains(s.seq))],
      gaps: gaps[sessionId] ?? const [],
    );
  }

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async => const OfflineList(sales: [], gaps: []);
}

OfflineSaleResult _result(OfflineSale s, {bool accepted = true, String? requestId}) => OfflineSaleResult(
  seq: s.seq,
  requestId: requestId ?? s.requestId,
  accepted: accepted,
  reason: accepted ? '' : 'price',
  number: 'R-${s.seq}',
  replayed: false,
);

void main() {
  var n = 0;
  final t0 = DateTime.utc(2026, 11, 24, 7);
  const bread = OfflinePrice(itemId: 'bread', name: 'Baguette', unit: 'piece', grossMinor: 120);
  const basket = [OfflineBasketLine(itemId: 'bread', quantity: '1')];

  TillOfflineQueue make(FaultyOfflineStore store) => TillOfflineQueue(store: store, newRequestId: () => 'req-${++n}');

  /// Sessions A and B with [a] and [b] sales each, every session numbering from 1.
  Future<TillOfflineQueue> twoSessions(FaultyOfflineStore store, {int a = 1, int b = 2}) async {
    final q = make(store);
    await q.cachePrices(const [bread]);
    for (final (id, count) in [('A', a), ('B', b)]) {
      await q.goOffline(sessionId: id, now: t0);
      for (var i = 0; i < count; i++) {
        await q.record(basket: basket, cashGivenMinor: 120, now: t0);
      }
    }
    return q;
  }

  OfflineSessionSync of(List<OfflineSessionSync>? all, String id) => all!.singleWhere((s) => s.sessionId == id);

  test('A reports gap 2 and B none: A keeps its gap, and each session\'s refused sale 1 is its own', () async {
    final q = await twoSessions(FaultyOfflineStore(), b: 1);
    final port = _Port()
      ..gaps['A'] = [2]
      ..refuse['A'] = {1}
      ..refuse['B'] = {1};
    final all = await q.sync(port, workspaceId: 'w', minorDigits: 2);
    expect(of(all, 'A').gaps, [2], reason: 'B answering with no gaps does not erase A\'s');
    expect(of(all, 'B').gaps, isEmpty);
    expect(of(all, 'A').refused.single.seq, 1);
    expect(of(all, 'B').refused.single.seq, 1);
    expect(of(all, 'A').refused.single.requestId, isNot(of(all, 'B').refused.single.requestId));
  });

  test('A fails while B accepts one and refuses one: both are reported with A\'s waiting sale, and again after a restart', () async {
    final store = FaultyOfflineStore();
    final q = await twoSessions(store);
    final port = _Port()
      ..fail['A'] = TimeoutException('no answer')
      ..refuse['B'] = {2};
    final all = await q.sync(port, workspaceId: 'w', minorDigits: 2);
    expect(of(all, 'A').failure, isA<TimeoutException>());
    expect(of(all, 'A').kept, 1);
    expect(of(all, 'B').acceptedCount, 1);
    expect(of(all, 'B').refused.single.seq, 2);
    expect(q.pendingCount, 1, reason: 'only A\'s sale waits');

    final again = make(store);
    await again.load();
    final unread = again.unread;
    expect(unread.single.sessionId, 'B', reason: 'B\'s answers outlive the app until they are read');
    expect(unread.single.acceptedCount, 1);
    expect(unread.single.refused.single.seq, 2);
    expect(again.pendingCount, 1);

    await again.reported(unread);
    final third = make(store);
    await third.load();
    expect(third.unread, isEmpty, reason: 'once read, the answers leave the device');
    expect(third.pendingCount, 1);
  });

  test('a partial answer sends the rest again, under the same request ids, one call per answered sale at most', () async {
    final q = await twoSessions(FaultyOfflineStore(), a: 3, b: 0);
    final port = _Port()..answer = (sales) => OfflineSyncAnswer(results: [_result(sales.first)], gaps: const []);
    final all = await q.sync(port, workspaceId: 'w', minorDigits: 2);
    expect(port.calls, 3);
    expect(of(all, 'A').acceptedCount, 3);
    expect(q.pendingCount, 0);
  });

  test('a sale keeps the time of its business through a change of the date, and a refused call sends the same sales again', () async {
    final store = FaultyOfflineStore(), chosen = t0.add(const Duration(days: 40));
    final q = make(store);
    await q.cachePrices(const [bread]);
    await q.goOffline(sessionId: 'A', now: chosen);
    await q.record(basket: basket, cashGivenMinor: 120, now: chosen.add(const Duration(minutes: 5)));
    // the date is set back meanwhile, so that the first call is refused as a whole: it carried an older date
    final sent = <List<OfflineSale>>[];
    final port = _Port()..fail['A'] = const PostgrestException(message: 'another date', code: DkCode.dkt03);
    final first = await q.sync(port, workspaceId: 'w', minorDigits: 2);
    expect(of(first, 'A').kept, 1, reason: 'the sale stays on the device');
    port
      ..fail.clear()
      ..answer = (sales) {
        sent.add(sales);
        return OfflineSyncAnswer(results: [for (final s in sales) _result(s)], gaps: const []);
      };
    final again = make(store); // also after the app was closed
    await again.load();
    await again.sync(port, workspaceId: 'w', minorDigits: 2);
    expect(sent.single.single.occurredAt, chosen.add(const Duration(minutes: 5)));
    expect(again.pendingCount, 0);
  });

  test('an empty answer stops the send of that session after one call and loses no sale', () async {
    final q = await twoSessions(FaultyOfflineStore(), a: 2, b: 0);
    final port = _Port()..answer = (_) => const OfflineSyncAnswer(results: [], gaps: []);
    final all = await q.sync(port, workspaceId: 'w', minorDigits: 2);
    expect(port.calls, 1);
    expect(of(all, 'A').failure, isA<OfflineSyncNoProgress>());
    expect(of(all, 'A').kept, 2);
    expect(q.pendingCount, 2);
  });

  test('an answer about other sales moves nothing: it stops after one call and every sale waits', () async {
    final q = await twoSessions(FaultyOfflineStore(), a: 2, b: 0);
    final port = _Port()..answer = (sales) => OfflineSyncAnswer(results: [_result(sales.first, requestId: 'someone-else')], gaps: const [9]);
    final all = await q.sync(port, workspaceId: 'w', minorDigits: 2);
    expect(port.calls, 1);
    expect(of(all, 'A').failure, isA<OfflineSyncNoProgress>());
    expect(of(all, 'A').results, isEmpty);
    expect(of(all, 'A').gaps, isEmpty, reason: 'an answer that moved nothing is not taken as the session\'s gaps');
    expect(q.pendingCount, 2);
  });

  test('an answer naming a sale twice counts it once', () async {
    final q = await twoSessions(FaultyOfflineStore(), b: 0);
    final port = _Port()..answer = (sales) => OfflineSyncAnswer(results: [_result(sales.first), _result(sales.first)], gaps: const []);
    final all = await q.sync(port, workspaceId: 'w', minorDigits: 2);
    expect(of(all, 'A').acceptedCount, 1);
  });
}
