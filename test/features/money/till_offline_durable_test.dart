// SPDX-License-Identifier: AGPL-3.0-or-later
// #4940 -- a sale is the device's only once it is written: a write that fails before it lands leaves no sale, no number taken
// and nothing to send twice; a write that lands and then fails keeps the sale once, under its original request id, whether
// the queue reads it back at once or a try again (or a restart) finds it by its attempt id; a sale already waiting is never
// lost, and a failed write never reads as a sale made.
import 'dart:convert';

import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/offline_store_faults.dart';

const _bread = OfflinePrice(
  itemId: 'bread',
  name: 'Baguette',
  unit: 'piece',
  grossMinor: 120,
);
const _basket = [OfflineBasketLine(itemId: 'bread', quantity: '1')];
final _t0 = DateTime.utc(2026, 12, 11, 9);

void main() {
  late FaultyOfflineStore store;
  var ids = 0;

  TillOfflineQueue make() =>
      TillOfflineQueue(store: store, newRequestId: () => 'id-${++ids}');

  Future<TillOfflineQueue> opened() async {
    final q = make();
    await q.cachePrices(const [_bread]);
    await q.goOffline(sessionId: 's1', now: _t0);
    return q;
  }

  List<Object?> storedSales() {
    final lanes = (jsonDecode(store.text!) as Map)['lanes'] as List;
    return [for (final l in lanes) ...((l as Map)['sales'] as List)];
  }

  setUp(() {
    store = FaultyOfflineStore();
    ids = 0;
  });

  test('a write that fails before it lands leaves no sale and no number; a try again and a restart make one', () async {
    final q = await opened();
    store.writeFaults.add(OfflineWriteFault.beforeCommit);
    await expectLater(
      q.record(basket: _basket, cashGivenMinor: 200, now: _t0, attemptId: 'a1'),
      throwsA(isA<OfflineStoreWriteFailed>()),
    );
    expect(q.pendingCount, 0);
    expect(storedSales(), isEmpty);
    final sale = await q.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a1',
    );
    expect(sale.seq, 1, reason: 'no number was taken by the failed write');
    expect(sale.requestId, 'a1');
    final again = make();
    await again.goOffline(sessionId: 's1', now: _t0);
    expect(again.pendingCount, 1);
    expect(
      (await again.record(
        basket: _basket,
        cashGivenMinor: 200,
        now: _t0,
        attemptId: 'a2',
      )).seq,
      2,
    );
  });

  test(
    'a write that lands and then fails keeps the sale once, read back at once',
    () async {
      final q = await opened();
      store.writeFaults.add(OfflineWriteFault.afterCommit);
      final sale = await q.record(
        basket: _basket,
        cashGivenMinor: 200,
        now: _t0,
        attemptId: 'a1',
      );
      expect(sale.requestId, 'a1');
      expect(q.pendingCount, 1);
      expect(storedSales(), hasLength(1));
    },
  );

  test('a write that lands while the store cannot be read back: the try again finds the sale under its attempt id', () async {
    final q = await opened();
    store
      ..writeFaults.add(OfflineWriteFault.afterCommit)
      ..readFails = true;
    await expectLater(
      q.record(basket: _basket, cashGivenMinor: 200, now: _t0, attemptId: 'a1'),
      throwsA(isA<OfflineStoreWriteFailed>()),
    );
    store.readFails = false;
    final sale = await q.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a1',
    );
    expect(sale.requestId, 'a1');
    expect(q.pendingCount, 1);
    expect(storedSales(), hasLength(1));
  });

  test('after a restart the same attempt finds the sale it landed, with its original request id', () async {
    final q = await opened();
    store
      ..writeFaults.add(OfflineWriteFault.afterCommit)
      ..readFails = true;
    await expectLater(
      q.record(basket: _basket, cashGivenMinor: 200, now: _t0, attemptId: 'a1'),
      throwsA(isA<OfflineStoreWriteFailed>()),
    );
    store.readFails = false;
    final restarted = make();
    final sale = await restarted.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a1',
    );
    expect(sale.requestId, 'a1');
    expect(restarted.pendingCount, 1);
  });

  test('a sale already waiting survives a failed write, and nothing new reads as made', () async {
    final q = await opened();
    await q.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a0',
    );
    store.writeFaults.add(OfflineWriteFault.beforeCommit);
    await expectLater(
      q.record(basket: _basket, cashGivenMinor: 500, now: _t0, attemptId: 'a1'),
      throwsA(isA<OfflineStoreWriteFailed>()),
    );
    expect(q.pending.map((s) => s.requestId), ['a0']);
    expect(storedSales(), hasLength(1));
  });

  test('a price list or a session that cannot be written is not the device\'s either', () async {
    final q = await opened();
    store.writeFaults.add(OfflineWriteFault.beforeCommit);
    await expectLater(
      q.goOffline(sessionId: 's2', now: _t0),
      throwsA(isA<OfflineStoreWriteFailed>()),
    );
    expect(q.sessionId, 's1');
  });
}
