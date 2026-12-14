// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4961 -- closing a drawer while this device holds cash it sold offline in the session and has not sent. Float 50, a confirmed
// sale of 20 and an unsent one of 10: a count of 80 is said to be that unsent cash, not an unexplained gain; sending it reads
// the expected cash again and the difference is gone. A lost answer is sent again by its request id and counted once, another
// session's waiting cash is never counted as this one's, a cashier cannot close while it waits, a manager closes anyway and the sales stay
// on the device, and a device whose offline state cannot be read says that it does not know.
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_drawer_screen.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/offline_store_faults.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _session = 'demo-session-1';
const _settings = DrawerSettings(blindCount: false, byDenomination: false, paidOutLimitMinor: 0);
final _t0 = DateTime.utc(2026, 12, 12, 9);

/// The server's side of an offline send: each sale reaches the drawer once, by its request id; [loseAnswer] loses the answer of
/// the next send after the sales were recorded.
class _Server implements TillOfflinePort {
  _Server(this.drawer);

  final DemoTillDrawer drawer;
  final Set<String> seen = {};
  bool loseAnswer = false;

  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince, required List<OfflineSale> sales, required int minorDigits}) async {
    for (final s in sales) {
      if (seen.add(s.requestId)) drawer.recordOfflineSale(sessionId, cashMinor: s.totalMinor, accepted: true, number: 'R-${s.seq}');
    }
    if (loseAnswer) {
      loseAnswer = false;
      throw StateError('the answer was lost');
    }
    return OfflineSyncAnswer(
      results: [for (final s in sales) OfflineSaleResult(seq: s.seq, requestId: s.requestId, accepted: true, reason: '', number: 'R-${s.seq}', replayed: false)],
      gaps: const [],
    );
  }

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async => const OfflineList(sales: [], gaps: []);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  var n = 0;

  /// The front till open on 50 with a confirmed sale of 20; this device holds an unsent sale of 10 of the session, and
  /// [otherSession] more of another session.
  Future<({DemoTillDrawer drawer, _Server server, FaultyOfflineStore store})> seed({int otherSession = 0}) async {
    final drawer = DemoTillDrawer()..canSeeFinances = () => true;
    await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: 5000);
    drawer.recordOfflineSale(_session, cashMinor: 2000, accepted: true);
    final store = FaultyOfflineStore();
    final q = TillOfflineQueue(store: store, newRequestId: () => 'seed-${++n}');
    await q.cachePrices(const [OfflinePrice(itemId: 'cake', name: 'Cake', unit: 'piece', grossMinor: 1000)]);
    for (final (id, count) in [('other-session', otherSession), (_session, 1)]) {
      await q.goOffline(sessionId: id, now: _t0);
      for (var i = 0; i < count; i++) {
        await q.record(basket: const [OfflineBasketLine(itemId: 'cake', quantity: '1')], cashGivenMinor: 1000, now: _t0);
      }
    }
    return (drawer: drawer, server: _Server(drawer), store: store);
  }

  Future<void> open(WidgetTester tester, ({DemoTillDrawer drawer, _Server server, FaultyOfflineStore store}) x, {bool manager = false}) async {
    await pumpApp(
      tester,
      TillDrawerScreen(workspaceId: 'ws-1', currency: 'EUR', canManage: manager),
      size: const Size(1440, 900),
      overrides: [
        tillDrawerPortProvider.overrideWithValue(x.drawer),
        drawerSettingsProvider.overrideWith((ref) => _settings),
        tillOfflineEnabledProvider.overrideWithValue(true),
        tillOfflinePortProvider.overrideWithValue(x.server),
        tillOfflineStoreFactoryProvider.overrideWithValue((_, _) => x.store),
      ],
    );
    await _settle(tester);
    await _tap(tester, 'drawer-close-demo-till-front');
  }

  Future<void> count(WidgetTester tester, String amount) async {
    await tester.enterText(_key('drawer-counted'), amount);
    await tester.pump();
  }

  testWidgets('80 counted on 70 expected is said to be the 10 not sent; sent, the expected cash is 80 and the close is even', (tester) async {
    final x = await seed();
    await open(tester, x);
    expect(find.text(_en.tillDrawerUnsent(1, '€10.00')), findsOneWidget);
    await count(tester, '80');
    expect(find.text(_en.tillDrawerUnsentExplains('€10.00')), findsOneWidget, reason: 'the 10 over is the unsent sale, not an unexplained gain');
    await _tap(tester, 'drawer-close-submit');
    expect(_key('drawer-close-unsent-error'), findsOneWidget, reason: 'a cashier does not close while the sale waits');
    expect(_key('drawer-closed-counts'), findsNothing);

    await _tap(tester, 'drawer-close-send');
    expect(_key('drawer-close-unsent'), findsNothing);
    expect(_key('drawer-close-unsent-explains'), findsNothing);
    expect((await x.drawer.expected('ws-1', sessionId: _session)).expectedMinor, 8000);
    await _tap(tester, 'drawer-close-submit');
    expect(find.text(_en.tillDrawerClosedSame), findsOneWidget);
  });

  testWidgets('an answer lost after the server kept the sale: sent again by its id, the 10 is counted once', (tester) async {
    final x = await seed();
    x.server.loseAnswer = true;
    await open(tester, x);
    await _tap(tester, 'drawer-close-send');
    expect(_key('drawer-close-unsent-still'), findsOneWidget);
    expect(find.text(_en.tillDrawerUnsent(1, '€10.00')), findsOneWidget, reason: 'the device does not know it arrived');
    await _tap(tester, 'drawer-close-send');
    expect(_key('drawer-close-unsent'), findsNothing);
    expect((await x.drawer.expected('ws-1', sessionId: _session)).expectedMinor, 8000, reason: 'not 9000: the same sale twice is one');
  });

  testWidgets('another session\'s waiting cash is not counted as this session\'s, before or after the send', (tester) async {
    final x = await seed(otherSession: 2);
    await open(tester, x);
    expect(find.text(_en.tillDrawerUnsent(1, '€10.00')), findsOneWidget, reason: 'only this session\'s one sale of 10');
    await count(tester, '80');
    await _tap(tester, 'drawer-close-send');
    expect(_key('drawer-close-unsent'), findsNothing);
    expect((await x.drawer.expected('ws-1', sessionId: _session)).expectedMinor, 8000, reason: 'the other session\'s 20 is not in this drawer');
    await _tap(tester, 'drawer-close-submit');
    expect(find.text(_en.tillDrawerClosedSame), findsOneWidget);
  });

  testWidgets('a manager closes anyway: the close goes through and the sale stays on the device', (tester) async {
    final x = await seed();
    await open(tester, x, manager: true);
    await count(tester, '70');
    await _tap(tester, 'drawer-close-anyway');
    await _tap(tester, 'drawer-close-submit');
    expect(_key('drawer-closed-counts'), findsOneWidget);
    final q = TillOfflineQueue(store: x.store, newRequestId: () => 'check');
    await q.load();
    expect(q.waitingIn(_session).count, 1);
  });

  testWidgets('a manager\'s close anyway is on the record: the day report names the 1 sale and its 10 still on the device', (tester) async {
    final x = await seed();
    await open(tester, x, manager: true);
    await count(tester, '70');
    await _tap(tester, 'drawer-close-anyway');
    await _tap(tester, 'drawer-close-submit');
    final day = await x.drawer.closeDay('ws-1', requestId: 'day', businessDate: '2026-12-12');
    final s = day.sessions.single;
    expect((s.closedWithUnsent, s.unsentCount, s.unsentMinor), (true, 1, 1000));
  });

  testWidgets('a manager closing on a device that cannot read its offline sales records that it did not know', (tester) async {
    final x = await seed();
    x.store.readFails = true;
    await open(tester, x, manager: true);
    await count(tester, '70');
    await _tap(tester, 'drawer-close-anyway');
    await _tap(tester, 'drawer-close-submit');
    expect(_key('drawer-closed-counts'), findsOneWidget);
    final s = (await x.drawer.closeDay('ws-1', requestId: 'day', businessDate: '2026-12-12')).sessions.single;
    expect((s.closedWithUnsent, s.unsentCount, s.unsentMinor), (true, null, null));
  });

  test('a close after the sales were sent carries no exception', () async {
    final x = await seed();
    await x.drawer.closeSession('ws-1', requestId: 'c', sessionId: _session, count: const DrawerCount(countedMinor: 7000, bankedMinor: 0));
    final s = (await x.drawer.closeDay('ws-1', requestId: 'day', businessDate: '2026-12-12')).sessions.single;
    expect((s.closedWithUnsent, s.unsentCount, s.unsentMinor), (false, null, null));
  });

  testWidgets('a device whose offline state cannot be read says it does not know, and a cashier does not close', (tester) async {
    final x = await seed();
    x.store.readFails = true;
    await open(tester, x);
    expect(find.text(_en.tillDrawerUnsentUnknown), findsOneWidget);
    expect(_key('drawer-close-send'), findsNothing);
    await count(tester, '70');
    await _tap(tester, 'drawer-close-submit');
    expect(_key('drawer-close-unsent-error'), findsOneWidget);
  });
}
