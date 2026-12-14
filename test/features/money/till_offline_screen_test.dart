// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 (CS11) -- the till when the connection is lost, as a cashier sees it at 390 and 1440: the till says it is offline and cash only,
// goes on selling from the prices it held, shows the receipt as recorded offline with its number on the till (no receipt number, not
// signed), and when the connection returns sends the sales and says what the server answered, each refused sale with its reason and
// each missing number; a send the server refuses because the
// session was closed says the sales stay for a manager, and offline data that cannot be read stops offline selling until a manager
// drops it after a warning.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show servicesProvider;
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/offline_store_faults.dart';
import '../../helpers/pump_app.dart';

/// A server that refuses the whole send, as it does for a session closed meanwhile.
class _ClosedSession implements TillOfflinePort {
  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince, required List<OfflineSale> sales, required int minorDigits}) =>
      throw const PostgrestException(message: 'open the till first', code: DkCode.dkl12);

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async => const OfflineList(sales: [], gaps: []);
}

/// A server that takes the first sale, refuses the second for its price and the third for its cash, and finds number 4
/// missing: what it answers for sales that broke its rules while the till was offline.
class _Mixed implements TillOfflinePort {
  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince, required List<OfflineSale> sales, required int minorDigits}) async =>
      OfflineSyncAnswer(
        results: [
          for (final s in sales)
            OfflineSaleResult(
              seq: s.seq,
              requestId: s.requestId,
              accepted: s.seq == 1,
              reason: switch (s.seq) { 1 => '', 2 => 'price', _ => 'cash' },
              number: s.seq == 1 ? 'R-00001' : '',
              replayed: false,
            ),
        ],
        gaps: const [4],
      );

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async => const OfflineList(sales: [], gaps: []);
}

final _en = AppLocalizationsEn();

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// #4958 -- how many times the till read the stock of its keys.
var _stockReads = 0;

Future<DemoTill> _open(WidgetTester tester, Size size, {FaultyOfflineStore? store, TillOfflinePort? offlinePort, String? decider = 'manager-1'}) async {
  final drawer = DemoTillDrawer();
  await drawer.openSession('ws-1', requestId: 'o', tillId: 'demo-till-front', floatMinor: 1000);
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, drawer: drawer);
  final config = DemoStockConfigCommands('ws-1');
  final ledger = DemoStockLedger('ws-1', config);
  final memory = store ?? FaultyOfflineStore();
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      // #4958 -- how many times the keys read the stock
      tillStockProvider.overrideWith((ref, workspaceId) async {
        _stockReads++;
        return const {};
      }),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(ledger)),
      servicesProvider.overrideWith((ref) async => [const ServiceItem(id: 'demo-item-milk', workspaceId: 'ws-1', name: 'Milk', priceCents: 210, active: true)]),
      tillPortProvider.overrideWithValue(till),
      tillOfflinePortProvider.overrideWithValue(offlinePort ?? till),
      tillDrawerPortProvider.overrideWithValue(drawer),
      tillSessionsEnabledProvider.overrideWithValue(true),
      tillOfflineEnabledProvider.overrideWithValue(true),
      tillOfflineStoreFactoryProvider.overrideWithValue((_, _) => memory),
      tillOfflineDeciderProvider.overrideWithValue(decider),
    ],
  );
  await _settle(tester);
  return till;
}

Future<void> _sellOffline(WidgetTester tester) async {
  await _tap(tester, 'till-key-demo-item-milk');
  await _tap(tester, 'till-pay');
  await tester.enterText(find.byKey(const ValueKey('till-cash-given')), '5');
  await _tap(tester, 'till-cash-confirm');
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('the till offline at ${size.width.toInt()}', () {
      testWidgets('online there is no offline banner', (tester) async {
        await _open(tester, size);
        await _tap(tester, 'till-key-demo-item-milk');
        expect(find.byKey(const ValueKey('till-offline-banner')), findsNothing);
        expect(find.byKey(const ValueKey('till-total')), findsOneWidget);
      });

      testWidgets('when the line is lost the till says offline and cash only, and sells from the prices it held', (tester) async {
        final till = await _open(tester, size);
        till.connected = false;
        await _tap(tester, 'till-key-demo-item-milk');
        expect(find.byKey(const ValueKey('till-offline-banner')), findsOneWidget);
        expect(find.text(_en.tillOfflineBanner), findsOneWidget);
        expect(find.byKey(const ValueKey('till-total')), findsOneWidget);
        await _tap(tester, 'till-pay');
        await tester.enterText(find.byKey(const ValueKey('till-cash-given')), '5');
        await _tap(tester, 'till-cash-confirm');
        expect(find.byKey(const ValueKey('till-offline-receipt')), findsOneWidget);
        expect(find.text(_en.tillOfflineRecorded(1)), findsOneWidget);
        expect(find.byKey(const ValueKey('till-offline-not-signed')), findsOneWidget);
        expect(find.byKey(const ValueKey('till-receipt')), findsNothing, reason: 'an offline sale has no receipt number yet');
        expect(find.byKey(const ValueKey('till-change')), findsOneWidget);
        await _tap(tester, 'till-next');
        expect(find.text(_en.tillOfflineWaiting(1)), findsOneWidget);
      });

      testWidgets('offline every tender but cash is refused: the card key goes, and the banner says cash only', (tester) async {
        final till = await _open(tester, size);
        await _tap(tester, 'till-key-demo-item-milk');
        expect(find.byKey(const ValueKey('till-pay-card')), findsOneWidget, reason: 'online the card is offered');
        till.connected = false;
        await _tap(tester, 'till-key-demo-item-milk');
        expect(find.text(_en.tillOfflineBanner), findsOneWidget);
        expect(find.byKey(const ValueKey('till-pay-card')), findsNothing, reason: 'offline only cash is taken');
        expect(find.byKey(const ValueKey('till-pay')), findsOneWidget);
      });

      testWidgets('when the connection returns the sales are sent and the answer is said', (tester) async {
        final till = await _open(tester, size);
        till.connected = false;
        await _sellOffline(tester);
        await _tap(tester, 'till-next');
        till.connected = true;
        await _tap(tester, 'till-offline-send');
        expect(find.byKey(const ValueKey('till-offline-report')), findsOneWidget);
        expect(find.text(_en.tillOfflineReportAccepted(1)), findsOneWidget);
        await _tap(tester, 'till-offline-report-ok');
        expect(find.byKey(const ValueKey('till-offline-banner')), findsNothing);
      });

      testWidgets('each sale the server refuses is named with its reason, its cash kept in the count, and a missing number is said', (tester) async {
        final till = await _open(tester, size, offlinePort: _Mixed());
        till.connected = false;
        for (var i = 0; i < 3; i++) {
          await _sellOffline(tester);
          await _tap(tester, 'till-next');
        }
        till.connected = true;
        final before = _stockReads;
        await _tap(tester, 'till-offline-send');
        expect(_stockReads, greaterThan(before), reason: '#4958: the sales sent took their goods, the keys read the stock again');
        expect(find.text(_en.tillOfflineReportAccepted(1)), findsOneWidget);
        expect(find.text(_en.tillOfflineReportRefused(2, _en.tillOfflineReasonPrice)), findsOneWidget);
        expect(find.text(_en.tillOfflineReportRefused(3, _en.tillOfflineReasonCash)), findsOneWidget);
        expect(find.byKey(const ValueKey('till-offline-refused-1')), findsNothing, reason: 'an accepted sale is not refused');
        expect(find.text(_en.tillOfflineGaps('4')), findsOneWidget);
        await _tap(tester, 'till-offline-report-ok');
        expect(find.byKey(const ValueKey('till-offline-banner')), findsNothing, reason: 'every sale was answered: none waits on the device');
      });

      testWidgets('a send refused because the session was closed says the sales stay for a manager', (tester) async {
        final till = await _open(tester, size, offlinePort: _ClosedSession());
        till.connected = false;
        await _sellOffline(tester);
        await _tap(tester, 'till-next');
        till.connected = true;
        await _tap(tester, 'till-offline-send');
        expect(find.text(_en.tillOfflineClosedSession), findsOneWidget);
        expect(find.text(_en.tillOfflineKept(1)), findsOneWidget);
        await _tap(tester, 'till-offline-report-ok');
        expect(find.text(_en.tillOfflineWaiting(1)), findsOneWidget, reason: 'the sale is still on the device');
      });

      testWidgets('offline data that cannot be read stops offline selling until it is dropped after a warning', (tester) async {
        final store = FaultyOfflineStore('not our data');
        await _open(tester, size, store: store);
        expect(find.byKey(const ValueKey('till-offline-unreadable-corrupt')), findsOneWidget);
        await _tap(tester, 'till-offline-discard');
        expect(find.byKey(const ValueKey('till-offline-discard-confirm')), findsOneWidget);
        await _tap(tester, 'till-offline-discard-cancel');
        expect(store.text, 'not our data');
        await _tap(tester, 'till-offline-discard');
        await _tap(tester, 'till-offline-discard-confirm');
        expect(find.byKey(const ValueKey('till-offline-unreadable-corrupt')), findsNothing);
        expect(store.text, isNull);
        expect(store.aside.single.$1, 'not our data', reason: '#4962: the data is kept aside before it is dropped');
      });

      testWidgets('#4962 a cashier is told that a manager decides, and is offered neither repair nor drop', (tester) async {
        final store = FaultyOfflineStore('not our data');
        await _open(tester, size, store: store, decider: null);
        expect(find.byKey(const ValueKey('till-offline-manager-decides')), findsOneWidget);
        expect(find.byKey(const ValueKey('till-offline-discard')), findsNothing);
        expect(find.byKey(const ValueKey('till-offline-repair')), findsNothing);
      });

      testWidgets("#4962 a newer app's data says to update the app and offers nothing to drop", (tester) async {
        final store = FaultyOfflineStore('{"v": 9}');
        await _open(tester, size, store: store);
        expect(find.text(_en.tillOfflineUnreadableNewer), findsOneWidget);
        expect(find.byKey(const ValueKey('till-offline-discard')), findsNothing);
        expect(store.text, '{"v": 9}');
      });

      testWidgets('#4962 data that does not add up is repaired by a manager, kept aside first', (tester) async {
        final source = FaultyOfflineStore();
        final q = TillOfflineQueue(store: source, newRequestId: () => 'r1');
        await q.cachePrices(const [OfflinePrice(itemId: 'demo-item-milk', name: 'Milk', unit: 'piece', grossMinor: 210)]);
        await q.goOffline(sessionId: 'other', now: DateTime.utc(2026, 12, 11, 9));
        await q.record(basket: const [OfflineBasketLine(itemId: 'demo-item-milk', quantity: '1')], cashGivenMinor: 500, now: DateTime.utc(2026, 12, 11, 9));
        final broken = source.text!.replaceFirst('"next_seq":2', '"next_seq":1');
        final store = FaultyOfflineStore(broken);
        await _open(tester, size, store: store);
        expect(find.text(_en.tillOfflineUnreadableInconsistent), findsOneWidget);
        await _tap(tester, 'till-offline-repair');
        expect(find.byKey(const ValueKey('till-offline-unreadable-inconsistent')), findsNothing);
        expect(store.aside.single.$1, broken);
      });
    });
  }
}
