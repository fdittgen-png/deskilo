// SPDX-License-Identifier: AGPL-3.0-or-later
// #4960 -- two app instances over one device's offline store: whatever they interleave (a sale, a price refresh, a send), each
// sale made stays queued or has its one server answer, numbers never repeat, and a writer that read before another wrote
// never writes over it; the store is kept per installation and business, and a store kept before moves into it once.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/backend/auth_secret_store.dart';
import 'package:deskilo/core/browser/cross_tab_lock.dart';
import 'package:deskilo/features/money/data/secure_offline_store.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/offline_store_faults.dart';
import '../../helpers/until_true.dart';

const _bread = OfflinePrice(
  itemId: 'bread',
  name: 'Baguette',
  unit: 'piece',
  grossMinor: 120,
);
const _flour = OfflinePrice(
  itemId: 'flour',
  name: 'Flour',
  unit: 'kg',
  grossMinor: 333,
);
const _basket = [OfflineBasketLine(itemId: 'bread', quantity: '1')];
final _t0 = DateTime.utc(2026, 12, 11, 9);

/// The server: answers every sale it is sent once it is let to.
class _Port implements TillOfflinePort {
  Completer<void>? gate;

  /// A send has reached the server, whether or not [gate] lets it be answered yet.
  bool reached = false;
  final sent = <String>[];

  @override
  Future<OfflineSyncAnswer> sync(
    String workspaceId, {
    required String sessionId,
    required DateTime offlineSince,
    required List<OfflineSale> sales,
    required int minorDigits,
  }) async {
    reached = true;
    await gate?.future;
    sent.addAll(sales.map((s) => s.requestId));
    return OfflineSyncAnswer(
      results: [
        for (final s in sales)
          OfflineSaleResult(
            seq: s.seq,
            requestId: s.requestId,
            accepted: true,
            reason: '',
            number: 'R-${s.seq}',
            replayed: false,
          ),
      ],
      gaps: const [],
    );
  }

  @override
  Future<OfflineList> list(
    String workspaceId, {
    required String sessionId,
  }) async => const OfflineList(sales: [], gaps: []);
}

class _Secrets implements AuthSecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async {
    // a storage that answers later, as the browser's does: another tab can act in between
    await Future<void>.delayed(Duration.zero);
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  late FaultyOfflineStore store;
  var ids = 0;

  TillOfflineQueue make() =>
      TillOfflineQueue(store: store, newRequestId: () => 'id-${++ids}');

  Future<TillOfflineQueue> opened() async {
    final q = make();
    await q.cachePrices(const [_bread, _flour]);
    await q.goOffline(sessionId: 's1', now: _t0);
    return q;
  }

  Future<List<OfflineSale>> afterRestart() async {
    final q = make();
    await q.goOffline(sessionId: 's1', now: _t0);
    return q.pending;
  }

  setUp(() {
    store = FaultyOfflineStore();
    ids = 0;
  });

  test('two tills retry one attempt concurrently and after restart without consuming another number', () async {
    final a = await opened();
    final b = make();
    await b.goOffline(sessionId: 's1', now: _t0);

    Future<OfflineSale> sell(TillOfflineQueue queue, String id) => queue.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: id,
    );

    final replies = await Future.wait([sell(a, 'same'), sell(b, 'same')]);
    expect(replies.map((s) => s.seq), [1, 1]);
    expect((await afterRestart()).single.requestId, 'same');

    final resumed = make();
    await resumed.goOffline(sessionId: 's1', now: _t0);
    expect((await sell(resumed, 'same')).seq, 1);
    expect((await sell(resumed, 'next')).seq, 2);
    expect((await afterRestart()).map((s) => s.requestId), ['same', 'next']);
  });

  test('two instances that read the same state each keep their sale, numbered one after the other', () async {
    final a = await opened();
    final b = make();
    await b.goOffline(sessionId: 's1', now: _t0);
    final first = await a.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a1',
    );
    final second = await b.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'b1',
    );
    expect([first.seq, second.seq], [1, 2]);
    final kept = await afterRestart();
    expect(kept.map((s) => s.requestId), ['a1', 'b1']);
    expect(kept.map((s) => s.seq), [1, 2]);
  });

  test('sales made at the same time by both instances are both kept, without a number twice', () async {
    final a = await opened();
    final b = make();
    await b.goOffline(sessionId: 's1', now: _t0);
    await Future.wait([
      for (var i = 0; i < 5; i++) ...[
        a.record(
          basket: _basket,
          cashGivenMinor: 200,
          now: _t0,
          attemptId: 'a$i',
        ),
        b.record(
          basket: _basket,
          cashGivenMinor: 200,
          now: _t0,
          attemptId: 'b$i',
        ),
      ],
    ]);
    final kept = await afterRestart();
    expect(kept.map((s) => s.requestId).toSet(), hasLength(10));
    expect(kept.map((s) => s.seq).toList()..sort(), [
      for (var i = 1; i <= 10; i++) i,
    ]);
  });

  test(
    'a price refresh in one instance does not drop a sale the other made',
    () async {
      final a = await opened();
      final b = make();
      await b.goOffline(sessionId: 's1', now: _t0);
      await a.record(
        basket: _basket,
        cashGivenMinor: 200,
        now: _t0,
        attemptId: 'a1',
      );
      await b.cachePrices(const [_bread]);
      expect((await afterRestart()).map((s) => s.requestId), ['a1']);
      expect((jsonDecode(store.text!) as Map)['prices'], hasLength(1));
    },
  );

  test('a send in one instance while the other sells: the sent sale leaves, the new one stays', () async {
    final a = await opened();
    final b = make();
    await b.goOffline(sessionId: 's1', now: _t0);
    await a.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a1',
    );
    final port = _Port()..gate = Completer<void>();
    final sending = a.sync(port, workspaceId: 'w', minorDigits: 2);
    await untilTrue(() => port.reached, reason: 'the sales were never sent');
    await b.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'b1',
    );
    port.gate!.complete();
    await sending;
    expect(port.sent, ['a1']);
    final kept = await afterRestart();
    expect(kept.map((s) => s.requestId), ['b1']);
    expect(kept.single.seq, 2);
  });

  test(
    'a writer that read before its successor wrote never writes over it',
    () async {
      final stale = await opened();
      final successor = make();
      await successor.goOffline(sessionId: 's1', now: _t0);
      await successor.record(
        basket: _basket,
        cashGivenMinor: 200,
        now: _t0,
        attemptId: 'n1',
      );
      await stale.goOffline(sessionId: 's2', now: _t0);
      final q = make();
      await q.load();
      expect(q.pendingCount, 1);
      expect(q.hasPending, isTrue);
    },
  );

  group('the secure store', () {
    test('two installations with the same business id keep apart', () async {
      final secrets = _Secrets();
      final one = SecureOfflineStore(
        secrets,
        workspaceId: 'w',
        installation: 'one.example',
        tillId: 't1',
      );
      final two = SecureOfflineStore(
        secrets,
        workspaceId: 'w',
        installation: 'two.example',
        tillId: 't1',
      );
      await one.write('{"v":2}');
      expect(await two.read(), isNull);
      expect(await one.read(), '{"v":2}');
    });

    test(
      'a store kept before goes to the till that reads it first',
      () async {
        final secrets = _Secrets()..values['till.offline.w'] = 'before';
        final store = SecureOfflineStore(
          secrets,
          workspaceId: 'w',
          installation: 'one.example',
          tillId: 't1',
        );
        expect(await store.read(), 'before');
        expect(await store.writeIf('before', 'after'), isTrue);
        expect(secrets.values, {'till.offline.one.example.w.t1': 'after'});
      },
    );

    test('two tills of one business keep apart (#4938)', () async {
      final secrets = _Secrets();
      SecureOfflineStore till(String id) =>
          SecureOfflineStore(secrets, workspaceId: 'w', installation: 'one.example', tillId: id);
      await till('t1').write('{"sales":1}');
      expect(await till('t2').read(), isNull);
      await till('t2').write('{"sales":2}');
      expect(await till('t1').read(), '{"sales":1}');
      expect(await till('t2').read(), '{"sales":2}');
    });

    test('a store kept per business goes to one till only, never to two (#4938)', () async {
      final secrets = _Secrets()..values['till.offline.one.example.w'] = 'unsent';
      SecureOfflineStore till(String id) =>
          SecureOfflineStore(secrets, workspaceId: 'w', installation: 'one.example', tillId: id);
      final read = await Future.wait([till('t1').read(), till('t2').read()]);
      expect(read.where((r) => r == 'unsent'), hasLength(1));
      expect(read.where((r) => r == null), hasLength(1));
      expect(secrets.values.keys, hasLength(1));
    });

    test('of two writers that read the same state, one lands and the other is told', () async {
      final secrets = _Secrets();
      final a = SecureOfflineStore(
        secrets,
        workspaceId: 'w',
        installation: 'one.example',
        tillId: 't1',
      );
      final b = SecureOfflineStore(
        secrets,
        workspaceId: 'w',
        installation: 'one.example',
        tillId: 't1',
      );
      final landed = await Future.wait([
        a.writeIf(null, 'a'),
        b.writeIf(null, 'b'),
      ]);
      expect(landed.where((l) => l), hasLength(1));
    });

    // #4960 -- two browser tabs are two apps over one storage: each keeps its own steps one at a time, and only the browser's
    // lock keeps one tab from landing between the other's read and write
    group('two tabs of the app', () {
      final held = <String, Future<void>>{};
      Future<T> browserLock<T>(String name, Future<T> Function() step) {
        final before = held[name] ?? Future<void>.value();
        final done = Completer<void>();
        held[name] = done.future;
        return before.then((_) => step()).whenComplete(done.complete);
      }

      Future<T> noLock<T>(String name, Future<T> Function() step) => step();

      List<SecureOfflineStore> tabs(_Secrets secrets, CrossTabLock lock) => [
        for (var i = 0; i < 2; i++)
          SecureOfflineStore(
            secrets,
            workspaceId: 'w',
            installation: 'one.example',
            tillId: 't1',
            lock: lock,
            turns: {},
          ),
      ];

      test('of two tabs that read the same state, one lands and the other is told', () async {
        final [a, b] = tabs(_Secrets(), browserLock);
        final landed = await Future.wait([a.writeIf(null, 'a'), b.writeIf(null, 'b')]);
        expect(landed.where((l) => l), hasLength(1));
      });

      test('without the lock, a tab lands between the other\'s read and write: what the lock is for', () async {
        final [a, b] = tabs(_Secrets(), noLock);
        final landed = await Future.wait([a.writeIf(null, 'a'), b.writeIf(null, 'b')]);
        expect(landed.where((l) => l), hasLength(2));
      });

      test('two tabs selling at once keep both sales, each under its own number', () async {
        final secrets = _Secrets();
        final [a, b] = tabs(secrets, browserLock);
        var n = 0;
        TillOfflineQueue queue(SecureOfflineStore s) => TillOfflineQueue(store: s, newRequestId: () => 'tab-${++n}');
        final one = queue(a);
        await one.cachePrices(const [_bread, _flour]);
        await one.goOffline(sessionId: 's1', now: _t0);
        final two = queue(b);
        await two.goOffline(sessionId: 's1', now: _t0);
        final sold = await Future.wait([
          one.record(basket: const [OfflineBasketLine(itemId: 'bread', quantity: '1')], cashGivenMinor: 500, now: _t0),
          two.record(basket: const [OfflineBasketLine(itemId: 'flour', quantity: '1')], cashGivenMinor: 500, now: _t0),
        ]);
        expect(sold.map((s) => s.seq).toSet(), hasLength(2));
        final after = queue(a);
        await after.goOffline(sessionId: 's1', now: _t0);
        expect(after.pending.map((s) => s.requestId).toSet(), sold.map((s) => s.requestId).toSet());
      });
    });
  });
}
