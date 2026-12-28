// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4967 -- no cash sale made offline is lost or counted twice, whatever fails and in whatever order. Each case makes sales
// through faults of the device's store, of the connection and of the server's day (a session closed, a price changed, an item
// gone, a second tab), then checks one list: every sale somebody paid for is one accepted sale, one named refusal, or still
// waiting on the device; and the server's receipts, cash and goods sold are exactly those of its accepted sales.
//
// The last test does so in 200 random orders. A failure names its seed; OFFLINE_SEED=<seed> starts with that order.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/offline_store_faults.dart';
import '../../helpers/offline_sync_server.dart';

const _prices = {'bread': 120, 'flour': 333, 'jam': 450};
final _t0 = DateTime.utc(2026, 12, 28, 9);

/// A till that sells offline: its store outlives the app, the app is opened again by [restart], and a second tab works on
/// the same store. It remembers what customers paid for, which is what everything else is compared with.
class _Till {
  _Till() {
    for (final s in ['morning', 'evening']) {
      server.open(s);
    }
    app = _app();
    tab = _app();
  }

  final store = FaultyOfflineStore();
  final server = OfflineSyncServer(prices: _prices);
  late TillOfflineQueue app;
  late TillOfflineQueue tab;

  /// Every sale the customer paid for, under its request id, with its session.
  final paid = <String, ({String session, OfflineSale sale})>{};

  /// What the app was told of each sale, over all sends and restarts.
  final told = <String, OfflineSaleResult>{};

  /// Why each session's last send stopped, or null.
  final stopped = <String, Object?>{};

  int _ids = 0;
  int _minutes = 0;

  TillOfflineQueue _app() => TillOfflineQueue(store: store, newRequestId: () => 'id-${++_ids}');

  void restart() => app = _app();
  void reopenTab() => tab = _app();

  Future<void> start({String session = 'morning', Map<String, int>? prices}) async {
    await app.cachePrices([
      for (final e in (prices ?? _prices).entries) OfflinePrice(itemId: e.key, name: e.key, unit: 'piece', grossMinor: e.value),
    ]);
    await app.goOffline(sessionId: session, now: _t0);
  }

  /// Sells [quantity] of [item]. As the screen does, it tries again under the same attempt when the store fails, and the
  /// customer has paid only once the sale is kept. Null when it was not: the basket is given up.
  Future<OfflineSale?> sell({TillOfflineQueue? by, String item = 'bread', String quantity = '1', int tries = 2}) async {
    final queue = by ?? app;
    final attempt = 'sale-${++_ids}';
    for (var i = 0; i < tries; i++) {
      try {
        final sale = await queue.record(
          basket: [OfflineBasketLine(itemId: item, quantity: quantity)],
          cashGivenMinor: 100000,
          now: _t0.add(Duration(seconds: ++_minutes)),
          attemptId: attempt,
        );
        paid[sale.requestId] = (session: queue.sessionId!, sale: sale);
        return sale;
      } on OfflineStoreWriteFailed {
        continue;
      }
    }
    return null;
  }

  Future<void> send({TillOfflineQueue? by}) async {
    final List<OfflineSessionSync>? out;
    try {
      out = await (by ?? app).sync(server, workspaceId: 'ws', minorDigits: 2);
    } on OfflineStoreWriteFailed {
      return; // the answers could not be kept: the sales go again and are answered as before
    }
    for (final s in out ?? const <OfflineSessionSync>[]) {
      stopped[s.sessionId] = s.failure;
      for (final r in s.results) {
        told[r.requestId] = r;
      }
    }
  }

  /// The one list, compared with what the server holds. [settled]: nothing is left to send but the sales of [closed].
  Future<void> check(String at, {bool settled = false, Set<String> closed = const {}}) async {
    final fresh = _app();
    await fresh.load();
    final waiting = <String>{};
    for (final id in ['morning', 'evening']) {
      final mine = paid.entries.where((e) => e.value.session == id).map((e) => e.value.sale);
      final held = fresh.waitingIn(id);
      final ofMine = await _waitingIds(id);
      expect(ofMine.toSet().length, ofMine.length, reason: '$at: a sale waits once in $id');
      expect(held.count, ofMine.length, reason: '$at: what $id says is waiting');
      expect(ofMine.toSet().difference({for (final s in mine) s.requestId}), isEmpty, reason: '$at: nothing waits in $id that nobody paid for');
      waiting.addAll(ofMine);
    }
    for (final e in paid.entries) {
      final onServer = server.sales[e.key];
      final where = '$at: ${e.key} (${e.value.session})';
      expect(onServer != null || waiting.contains(e.key), isTrue, reason: '$where is lost');
      if (onServer != null) {
        expect(onServer.sessionId, e.value.session, reason: where);
        expect(onServer.totalMinor, e.value.sale.totalMinor, reason: where);
        expect(onServer.result.accepted || onServer.result.reason.isNotEmpty, isTrue, reason: '$where is refused without a reason');
      }
      if (!waiting.contains(e.key)) {
        final answer = told[e.key];
        expect(answer, isNotNull, reason: '$where left the device without an answer');
        expect((answer!.accepted, answer.reason, answer.number), (onServer!.result.accepted, onServer.result.reason, onServer.result.number), reason: where);
      } else if (settled) {
        expect(closed, contains(e.value.session), reason: '$where still waits although its session is open: ${stopped[e.value.session]}');
      }
    }
    expect(server.sales.keys.toSet().difference(paid.keys.toSet()), isEmpty, reason: '$at: the server holds a sale nobody paid for');
    // the drawer: what the server counted for this till is what its customers paid for the accepted sales
    final accepted = [for (final e in paid.entries) if (server.sales[e.key]?.result.accepted ?? false) e.value.sale];
    final sold = <String, int>{};
    for (final s in accepted) {
      OfflineSyncServer.soldBy(s).forEach((item, n) => sold[item] = (sold[item] ?? 0) + n);
    }
    expect((server.receipts, server.cashMinor), (accepted.length, accepted.fold(0, (a, s) => a + s.totalMinor)), reason: '$at: receipts and cash');
    expect(server.sold, sold, reason: '$at: goods sold');
    expect({for (final s in server.accepted) s.result.number}, hasLength(server.receipts), reason: '$at: one number for each receipt');
    // a number belongs to one sale of its session and device
    final numbers = [for (final e in paid.values) '${e.session}/${e.sale.deviceId}/${e.sale.seq}'];
    expect(numbers.toSet(), hasLength(numbers.length), reason: '$at: a sale number is used twice');
  }

  /// The request ids waiting in [session], read by an app of its own.
  Future<List<String>> _waitingIds(String session) async {
    // a copy of the store: looking changes nothing of the device
    final look = TillOfflineQueue(store: FaultyOfflineStore(store.text), newRequestId: () => 'look');
    await look.goOffline(sessionId: session, now: _t0);
    return [for (final s in look.pending) s.requestId];
  }

  /// Restart, the connection back twice, restart: after it everything that can be answered is.
  Future<void> recover(String at) async {
    restart();
    await check('$at, after a restart');
    await send();
    await check('$at, back online');
    await send();
    await check('$at, back online again');
    restart();
  }
}

bool _closed(Object? failure) => failure is PostgrestException && failure.code == DkCode.dkl12;

void main() {
  group('a cut at each point, then restart, the connection back twice, and restart', () {
    for (final (name, fault) in [('before the sale is written', OfflineWriteFault.beforeCommit), ('after the sale is written', OfflineWriteFault.afterCommit)]) {
      test(name, () async {
        final t = _Till();
        await t.start();
        await t.sell();
        t.store.writeFaults.add(fault);
        expect(await t.sell(item: 'flour', quantity: '1.5'), isNotNull, reason: 'tried again, it is kept');
        await t.sell(item: 'jam');
        await t.recover(name);
        await t.check(name, settled: true);
        expect(t.server.receipts, 3);
      });
    }

    test('after the server kept the sales', () async {
      final t = _Till();
      await t.start();
      await t.sell();
      await t.sell(item: 'flour');
      t.server.cuts.add(OfflineCut.after);
      await t.send();
      expect((t.server.receipts, t.app.pendingCount), (2, 2));
      await t.recover('answer lost');
      await t.check('answer lost', settled: true);
      expect(t.server.receipts, 2);
    });

    test('after the server answered, before the device kept the answer', () async {
      final t = _Till();
      await t.start();
      await t.sell();
      t.store.writeFaults.add(OfflineWriteFault.beforeCommit);
      await t.send();
      await t.recover('answer not kept');
      await t.check('answer not kept', settled: true);
      expect(t.server.receipts, 1);
    });

    test('in the middle of a send of more than one batch', () async {
      final t = _Till();
      await t.start();
      for (var i = 0; i < 205; i++) {
        await t.sell();
      }
      t.server.cuts.addAll([null, OfflineCut.after]);
      await t.send();
      expect((t.server.receipts, t.app.pendingCount), (205, 5), reason: 'the first batch is answered, the second is not');
      await t.recover('second batch cut');
      await t.check('second batch cut', settled: true);
      expect(t.server.receipts, 205);
    });

    test('while the session is closed: what the server had is answered, a sale it never saw waits', () async {
      final t = _Till();
      await t.start();
      await t.sell();
      t.server.cuts.add(OfflineCut.after);
      t.server.onKept = (_) async => t.server.close('morning');
      await t.send();
      t.server.onKept = null;
      await t.recover('answer lost, session closed');
      await t.check('answer lost, session closed', settled: true);
      expect(t.server.receipts, 1);

      await t.start();
      await t.sell();
      await t.recover('a sale for the closed session');
      expect(_closed(t.stopped['morning']), isTrue, reason: 'the send says that the session is closed');
      await t.check('a sale for the closed session', settled: true, closed: {'morning'});
      expect((t.server.receipts, t.app.pendingCount), (1, 0), reason: 'the app was just opened and has read nothing yet');
      await t.app.load();
      expect(t.app.pendingCount, 1);
    });
  });

  test('230 sales over two sessions: one refused, a price changed, a second tab selling, one session closed in between', () async {
    final t = _Till();
    await t.start();
    for (var i = 0; i < 209; i++) {
      await t.sell(item: i == 7 ? 'jam' : 'bread');
    }
    await t.start(session: 'evening');
    for (var i = 0; i < 10; i++) {
      await t.sell(item: 'flour');
    }
    await t.sell();
    // the jam is no longer sold, and flour costs more since
    t.server.prices.remove('jam');
    t.server.prices['flour'] = 340;
    await t.tab.goOffline(sessionId: 'morning', now: _t0);
    t.server.onKept = (call) async {
      if (call != 1) return;
      for (var i = 0; i < 10; i++) {
        await t.sell(by: t.tab);
      }
    };
    await t.send();
    t.server.onKept = null;
    expect(t.paid, hasLength(230));
    await t.check('the first send');
    expect(t.told.values.where((r) => r.reason == 'item'), hasLength(1), reason: 'the jam, in the first batch');
    expect(t.told.values.where((r) => r.reason == 'price'), hasLength(10), reason: 'the flour, each by its name');

    t.server.close('morning');
    await t.recover('the morning closed');
    await t.check('the morning closed', settled: true, closed: {'morning'});
    expect(_closed(t.stopped['morning']), isTrue);
    await t.app.load();
    expect((t.server.sales.length, t.app.pendingCount), (220, 10), reason: 'the ten sold in the other tab came after the close');
  });

  test('a tab that still sells after another one sent everything: its sale waits, and is sent', () async {
    final t = _Till();
    await t.start();
    await t.sell();
    await t.tab.goOffline(sessionId: 'morning', now: _t0);
    await t.send();
    expect(await t.sell(by: t.tab), isNotNull);
    await t.recover('sold after the send');
    await t.check('sold after the send', settled: true);
    expect(t.server.receipts, 2);
  });

  test('a sale that is still being written while others are sent is not sent before the device has it', () async {
    final t = _Till();
    await t.start();
    await t.sell();
    await t.start(session: 'evening');
    await t.sell();
    final written = Completer<void>();
    Future<OfflineSale?>? selling;
    // the morning is sent; before the evening goes, a sale is rung up there, and the device has no room for it
    t.server.onKept = (call) async {
      if (call != 1) return written.complete();
      t.store
        ..slow = written.future
        ..writeFaults.add(OfflineWriteFault.beforeCommit);
      selling = t.sell(item: 'jam', tries: 1);
      await pumpEventQueue();
    };
    await t.send();
    t.server.onKept = null;
    expect(await selling, isNull, reason: 'nobody paid for it');
    await t.recover('a sale not kept while sending');
    await t.check('a sale not kept while sending', settled: true);
    expect(t.server.receipts, 2);
  });

  test('a full store refuses the sale before cash is taken, and the earlier ones stay', () async {
    final t = _Till();
    await t.start();
    await t.sell();
    await t.sell(item: 'flour');
    t.store.writeFaults.addAll([OfflineWriteFault.beforeCommit, OfflineWriteFault.beforeCommit]);
    expect(await t.sell(item: 'jam'), isNull, reason: 'no room: the till says so and nobody pays');
    expect(t.app.pendingCount, 2);
    await t.recover('a full store');
    await t.check('a full store', settled: true);
    expect(t.server.receipts, 2);
  });

  test('200 random orders of the same faults', () async {
    final first = int.tryParse(Platform.environment['OFFLINE_SEED'] ?? '') ?? 4967;
    final took = Stopwatch()..start();
    for (var seed = first; seed < first + 200; seed++) {
      final done = <String>[];
      try {
        await _randomOrder(Random(seed), done);
      } on Object catch (e, st) {
        Error.throwWithStackTrace(TestFailure('OFFLINE_SEED=$seed fails after: ${done.join(', ')}\n${e is OfflineStoreUnreadable ? e.kind : e}'), st);
      }
    }
    expect(took.elapsed, lessThan(const Duration(seconds: 30)));
  });
}

/// One day of a till in a random order, checked after every step; [done] names the steps for a failure.
Future<void> _randomOrder(Random random, List<String> done) async {
  final t = _Till();
  const items = ['bread', 'flour', 'jam'];
  const quantities = ['1', '2', '0.5'];
  T any<T>(List<T> of) => of[random.nextInt(of.length)];
  await t.start();
  await t.tab.goOffline(sessionId: 'morning', now: _t0);
  final steps = <String, Future<void> Function()>{
    'sell': () async => t.sell(item: any(items), quantity: any(quantities)),
    'sell in the tab': () async => t.sell(by: t.tab, item: any(items), quantity: any(quantities)),
    'sell on a failing store': () async {
      t.store.writeFaults.add(any(OfflineWriteFault.values));
      await t.sell(item: any(items));
      t.store.writeFaults.clear();
    },
    'no room': () async {
      t.store.writeFaults.addAll([OfflineWriteFault.beforeCommit, OfflineWriteFault.beforeCommit]);
      await t.sell(item: any(items));
      t.store.writeFaults.clear();
    },
    'send': t.send,
    'send from the tab': () => t.send(by: t.tab),
    'both send at once': () async => Future.wait([t.send(), t.send(by: t.tab)]),
    'send without connection': () async {
      t.server.cuts.add(OfflineCut.before);
      await t.send();
      t.server.cuts.clear();
    },
    'send, answer lost': () async {
      t.server.cuts.addAll([any([null, OfflineCut.after]), OfflineCut.after]);
      await t.send();
      t.server.cuts.clear();
    },
    'send, answer not kept': () async {
      t.store.writeFaults.add(any(OfflineWriteFault.values));
      await t.send();
      t.store.writeFaults.clear();
    },
    'sell while sending': () async {
      t.server.onKept = (_) async {
        t.server.onKept = null;
        await t.sell(by: any([t.app, t.tab]), item: any(items));
      };
      await t.send();
      t.server.onKept = null;
    },
    'restart': () async => t.restart(),
    'the tab opens again': () async => t.reopenTab(),
    'another session': () async {
      final open = ['morning', 'evening'].where(t.server.isOpen).toList();
      if (open.isNotEmpty) await t.start(session: any(open), prices: any([_prices, t.server.prices]));
    },
    'a price changes': () async => t.server.prices.update(any(items), (p) => p + 10),
    'the session closes': () async {
      // seldom, or most orders would end with nothing left to send
      if (random.nextInt(4) == 0) t.server.close(any(['morning', 'evening']));
    },
  };
  for (var i = 0; i < 25; i++) {
    final step = any(steps.keys.toList());
    done.add(step);
    await steps[step]!();
    await t.check(step);
  }
  await t.recover('at the end');
  await t.check('at the end', settled: true, closed: {for (final s in ['morning', 'evening']) if (!t.server.isOpen(s)) s});
}
