// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 (CS11) -- the till session selling offline against a server that goes away and comes back: a call with no answer puts the
// till offline, it sells for cash from the prices it held and records each sale under the next number of its session, and when the
// connection returns the sales are sent in order and the answer is shown. A line with no price is not sold, cash short of the total
// is refused, a send the server refuses as a whole keeps the sales on the device, a store that cannot be read stops offline selling,
// and a business that does not sell offline is told, as before, that the pricing failed.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:deskilo/features/money/presentation/till_offline_mode.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import '../../helpers/offline_store_faults.dart';
import '../../helpers/until_true.dart';

class _Server implements TillPort, TillOfflinePort {
  bool down = false;
  Exception? refuseSync;
  String? lostSession;
  final Set<int> refuseSeq = {};
  final List<OfflineSale> received = [];

  @override
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId, required int amountMinor}) =>
      throw UnimplementedError('this fake takes no card');

  @override
  Future<({String state, String? reconciliation})> resolveCard(String workspaceId, {required String requestId, required String tenderId, required String outcome, String providerRef = ''}) =>
      throw UnimplementedError('this fake takes no card');

  @override
  Future<TillReadiness> readiness(String workspaceId) async {
    if (down) throw StateError('no connection');
    return const TillReadiness(country: 'FR', fiscalObligation: 'none', ready: true, operations: []);
  }

  @override
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId) => throw UnimplementedError();

  @override
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines, String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) async {
    if (down) throw StateError('no connection');
    final gross = 100 * lines.length;
    return TillDraft(
      receiptId: receiptId ?? 'r-1',
      revision: (expectedRevision ?? 0) + 1,
      totals: TillTotals(netMinor: gross, taxMinor: 0, grossMinor: gross, currency: 'EUR'),
      lines: [for (final l in lines) TillPricedLine(label: l.name, grossMinor: 100, quantity: l.quantity)],
      issueReceipt: 'supported',
    );
  }

  @override
  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<TillTender> tenders}) =>
      throw UnimplementedError();

  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince, required List<OfflineSale> sales, required int minorDigits}) async {
    if (down || sessionId == lostSession) throw StateError('no connection');
    if (refuseSync case final e?) throw e;
    received.addAll(sales);
    return OfflineSyncAnswer(
      results: [
        for (final s in sales)
          OfflineSaleResult(seq: s.seq, requestId: s.requestId, accepted: !refuseSeq.contains(s.seq), reason: refuseSeq.contains(s.seq) ? 'price' : '', number: 'R-${s.seq}', replayed: false),
      ],
      gaps: const [],
    );
  }

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async => const OfflineList(sales: [], gaps: []);
}

void main() {
  const bread = TillKey(id: 'bread', name: 'Baguette', unit: 'piece', grossMinor: 120);
  const milk = TillKey(id: 'milk', name: 'Milk', unit: 'l'); // no price on the device
  final t0 = DateTime.utc(2026, 11, 24, 7);
  var n = 0;

  Future<({TillSession session, _Server server, FaultyOfflineStore store, TillOfflineQueue queue})> make({bool offline = true, Set<String> passes = const {}}) async {
    final server = _Server();
    final store = FaultyOfflineStore();
    final queue = TillOfflineQueue(store: store, newRequestId: () => 'id-${++n}');
    final session = TillSession(port: server, workspaceId: 'w', requestIds: () => 'req-${++n}', callTimeout: const Duration(seconds: 1), passes: () => passes)..tillId = 'till-1';
    if (offline) {
      session.configureOffline(
        TillOfflineKit(queue: queue, port: server, currency: 'EUR', minorDigits: 2, now: () => t0, reconnectEvery: const Duration(days: 1)),
        sessionId: 'sess-1',
      );
      await session.cacheOfflinePrices(const [bread, milk]);
    }
    addTearDown(session.dispose);
    return (session: session, server: server, store: store, queue: queue);
  }

  Future<void> ring(TillSession s, TillKey k) => s.add(itemId: k.id, name: k.name, unit: k.unit);

  test('online it prices through the server and is not offline', () async {
    final x = await make();
    await ring(x.session, bread);
    expect(x.session.offline.value.active, false);
    expect(x.session.state.value.draft!.receiptId, 'r-1');
  });

  test('a call with no answer puts the till offline: the basket is priced from the device and only cash is taken', () async {
    final x = await make();
    x.server.down = true;
    await ring(x.session, bread);
    await ring(x.session, bread);
    expect(x.session.offline.value.active, true);
    final draft = x.session.state.value.draft!;
    expect(draft.receiptId, 'offline');
    expect(draft.totals.grossMinor, 240);
    expect(x.session.state.value.problem, isNull);
    await x.session.payCash(300);
    final sold = x.session.state.value.sold!;
    expect(sold.totals.grossMinor, 240);
    expect(x.session.state.value.change, 60);
    expect(x.session.offline.value.sale!.seq, 1);
    expect(x.session.offline.value.waiting, 1);
  });

  test('each offline sale takes the next number, and the next customer starts clean but offline', () async {
    final x = await make();
    x.server.down = true;
    await ring(x.session, bread);
    await x.session.payCash(120);
    x.session.next();
    expect(x.session.state.value.empty, true);
    expect(x.session.offline.value.active, true);
    expect(x.session.offline.value.sale, isNull);
    await ring(x.session, bread);
    await x.session.payCash(200);
    expect(x.session.offline.value.sale!.seq, 2);
    expect(x.session.offline.value.waiting, 2);
  });

  test('a line the device holds no price for is not sold offline, and nothing is recorded', () async {
    final x = await make();
    x.server.down = true;
    await ring(x.session, milk);
    expect(x.session.state.value.draft, isNull);
    expect(x.session.state.value.problem, isA<TillOfflineNoPrice>());
    expect(x.queue.pendingCount, 0);
  });

  test('cash short of the total is refused and nothing is recorded', () async {
    final x = await make();
    x.server.down = true;
    await ring(x.session, bread);
    await x.session.payCash(100);
    expect(x.session.state.value.problem, isA<TillCashShort>());
    expect(x.session.state.value.sold, isNull);
    expect(x.queue.pendingCount, 0);
  });

  test('while the connection is still down the till stays offline and keeps its sales', () async {
    final x = await make();
    x.server.down = true;
    await ring(x.session, bread);
    await x.session.payCash(120);
    await x.session.reconnect();
    expect(x.session.offline.value.active, true);
    expect(x.session.offline.value.syncing, false);
    expect(x.session.offline.value.waiting, 1);
    expect(x.server.received, isEmpty);
  });

  test('when the connection is back the sales are sent in order, the till is online, and the answer is shown', () async {
    final x = await make();
    x.server.down = true;
    await ring(x.session, bread);
    await x.session.payCash(120);
    x.session.next();
    await ring(x.session, bread);
    await x.session.payCash(120);
    x.session.next();
    x.server
      ..down = false
      ..refuseSeq.add(2);
    await x.session.reconnect();
    final status = x.session.offline.value;
    expect(status.active, false);
    expect(status.waiting, 0);
    expect(x.server.received.map((s) => s.seq), [1, 2]);
    expect(status.report!.accepted, 1);
    expect(status.report!.sessions.single.refused.single.reason, 'price');
    x.session.dismissOfflineReport();
    expect(x.session.offline.value.report, isNull);
  });

  test('a send the server refuses as a whole (a closed session) keeps the sales on the device and says so', () async {
    final x = await make();
    x.server.down = true;
    await ring(x.session, bread);
    await x.session.payCash(120);
    x.session.next();
    x.server
      ..down = false
      ..refuseSync = const PostgrestException(message: 'open the till first', code: DkCode.dkl12);
    await x.session.reconnect();
    final status = x.session.offline.value;
    expect(status.active, false);
    expect(status.waiting, 1);
    expect(status.report!.sessions.single.failure, isA<PostgrestException>());
    expect(status.report!.kept, 1);
  });

  test('#4941 a session whose send gets no answer keeps the till offline, and the other session\'s answer is shown and kept until read', () async {
    final x = await make();
    // a sale of an earlier session of this device waits beside the current one
    await x.queue.goOffline(sessionId: 'sess-0', now: t0);
    await x.queue.record(basket: const [OfflineBasketLine(itemId: 'bread', quantity: '1')], cashGivenMinor: 120, now: t0);
    x.server.down = true;
    await ring(x.session, bread);
    await x.session.payCash(120);
    x.session.next();
    x.server
      ..down = false
      ..lostSession = 'sess-0';
    await x.session.reconnect();
    final status = x.session.offline.value;
    expect(status.active, true, reason: 'a session still without an answer keeps the till offline');
    expect(status.waiting, 1);
    final sessions = status.report!.sessions;
    expect(sessions.map((s) => s.sessionId), ['sess-0', 'sess-1']);
    expect(sessions.first.failure, isA<StateError>());
    expect(sessions.first.kept, 1);
    expect(sessions.last.acceptedCount, 1);
    expect(x.queue.unread.single.sessionId, 'sess-1');
    x.session.dismissOfflineReport();
    await untilTrue(() => x.queue.unread.isEmpty, reason: 'the report was never marked as read');
    expect(x.queue.unread, isEmpty);
  });

  test('a basket in progress when the connection returns is priced again by the server', () async {
    final x = await make();
    x.server.down = true;
    await ring(x.session, bread);
    x.server.down = false;
    await x.session.reconnect();
    expect(x.session.offline.value.active, false);
    expect(x.session.state.value.draft!.receiptId, 'r-1');
  });

  test('a store that cannot be read stops offline selling: the pricing fails as it did, and recovery drops the store', () async {
    final x = await make();
    x.store.text = 'not the offline state'; // #4962: a newer app's state is never discarded; text that is not ours is
    final fresh = TillOfflineQueue(store: x.store, newRequestId: () => 'id-${++n}');
    final session = TillSession(port: x.server, workspaceId: 'w', requestIds: () => 'req-${++n}')..tillId = 'till-1';
    addTearDown(session.dispose);
    session.configureOffline(TillOfflineKit(queue: fresh, port: x.server, currency: 'EUR', minorDigits: 2, now: () => t0, reconnectEvery: const Duration(days: 1)), sessionId: 'sess-1');
    await session.cacheOfflinePrices(const [bread]);
    expect(session.offline.value.unreadable, true);
    x.server.down = true;
    await ring(session, bread);
    expect(session.offline.value.active, false);
    expect(session.state.value.problem, isNotNull);
    await session.discardOfflineStore();
    expect(session.offline.value.unreadable, false);
    expect(x.store.text, isNull);
  });

  test('a business that does not sell offline is told that the pricing failed, and the till does not go offline', () async {
    final x = await make(offline: false);
    x.server.down = true;
    await ring(x.session, bread);
    expect(x.session.offline.value.active, false);
    expect(x.session.state.value.problem, isNotNull);
  });

  // #4939 -- a basket the offline sale cannot carry as it is never goes offline as something else: it waits for the connection
  group('a basket that needs the connection (#4939)', () {
    const lot = TillLot(id: 'lot-1', code: 'L1', quantity: '10');
    final cases = <String, Future<void> Function(TillSession s)>{
      'a deposit brought back': (s) => s.addReturn(itemId: 'bread', name: 'Baguette', unit: 'piece'),
      'a discount': (s) => s.setPricing(0, discount: '10'),
      'a price of its own': (s) => s.setPricing(0, price: '0.80', reason: 'stale'),
      'a lot': (s) => s.setLot(0, lot),
      'a named piece': (s) => s.addPiece(itemId: 'bread', name: 'Baguette', unit: 'piece', tag: 'P-1', twice: 'twice'),
      'a customer': (s) => s.setCustomer(const TillCustomer(id: 'm-1', name: 'Ada')),
      'a note': (s) => s.setNote('for the party'),
    };
    for (final MapEntry(key: what, value: change) in cases.entries) {
      test('$what, when the pricing gets no answer: no charge, no sale, nothing kept; back online it is priced as it was', () async {
        final x = await make();
        await ring(x.session, bread);
        expect(x.session.state.value.draft, isNotNull);
        x.server.down = true;
        await change(x.session);
        final state = x.session.state.value;
        expect(state.problem, isA<TillNeedsConnection>(), reason: what);
        expect(state.draft, isNull, reason: 'nothing to pay');
        expect(state.sold, isNull);
        expect(x.session.offline.value.active, false, reason: 'the till does not sell this offline');
        await x.session.payCash(1000);
        expect(x.session.state.value.sold, isNull);
        expect(x.queue.pendingCount, 0, reason: 'no sale is kept on the device');
        final kept = x.session.state.value.lines;

        x.server.down = false;
        await x.session.retry();
        expect(x.session.state.value.draft, isNotNull, reason: 'priced online, as it was');
        expect(x.session.state.value.lines, kept);
        expect(x.session.state.value.lines.any((l) => l.returned), what == 'a deposit brought back');
      });
    }

    test('a pass is never sold offline, whose sales name nobody to hold it: the basket stays until the connection is back (#5649)', () async {
      final x = await make(passes: {'bread'});
      x.server.down = true;
      await ring(x.session, bread);
      expect(x.session.state.value.problem, isA<TillNeedsConnection>().having((p) => p.line, 'line', 'Baguette'));
      await x.session.payCash(500);
      expect(x.queue.pendingCount, 0, reason: 'no cash is taken for it');
      x.server.down = false;
      await x.session.retry();
      expect(x.session.state.value.draft, isNotNull, reason: 'priced online, as it was');
    });

    test('offline already, a line it cannot carry is refused by name and the basket stays; a plain sale still goes', () async {
      final x = await make();
      x.server.down = true;
      await ring(x.session, bread);
      expect(x.session.offline.value.active, true);
      await x.session.setPricing(0, discount: '10');
      expect(x.session.state.value.problem, isA<TillNeedsConnection>().having((p) => p.line, 'line', 'Baguette'));
      expect(x.session.state.value.draft, isNull);
      await x.session.payCash(500);
      expect(x.queue.pendingCount, 0);
      await x.session.setPricing(0);
      expect(x.session.state.value.draft, isNotNull, reason: 'the plain line sells offline again');
      await x.session.payCash(120);
      expect(x.queue.pendingCount, 1);
      x.server.down = false;
      await x.session.reconnect();
      expect(x.server.received, hasLength(1), reason: 'an ordinary cash sale is sent exactly once');
    });
  });
}
