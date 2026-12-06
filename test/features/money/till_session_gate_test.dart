// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- the till of a business that runs till sessions: with no till open it offers to open one instead of selling,
// with one open it sells on it (the sale goes to that till's session), and with several it asks which. Off, nothing
// changes (till_screen_test.dart). #4366: a till set to offer its receipt to share opens it as the sale is made, and
// one following its device does not.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart' show DrawerTillEdit, TillReceiptOffer, TillSettingsEdit;
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _open(WidgetTester tester, DemoTillDrawer drawer, Size size) async {
  final config = DemoStockConfigCommands('ws-1');
  final ledger = DemoStockLedger('ws-1', config);
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(ledger)),
      tillPortProvider.overrideWithValue(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, drawer: drawer)),
      tillDrawerPortProvider.overrideWithValue(drawer),
      tillSessionsEnabledProvider.overrideWithValue(true),
    ],
  );
  await _settle(tester);
}

void main() {
  for (final size in const [Size(390, 844), Size(1024, 768), Size(1440, 900)]) {
    group('the till with sessions at ${size.width.toInt()}', () {
      testWidgets('no open till: it offers to open one and sells nothing', (tester) async {
        await _open(tester, DemoTillDrawer(), size);
        expect(find.byKey(const ValueKey('till-open-first')), findsOneWidget);
        expect(find.byKey(const ValueKey('till-keys')), findsNothing);
      });

      testWidgets('one open till: the keys are there and a sale is made on it', (tester) async {
        final drawer = DemoTillDrawer();
        await drawer.openSession('ws-1', requestId: 'o', tillId: 'demo-till-front', floatMinor: 1000);
        await _open(tester, drawer, size);
        await tester.tap(find.byKey(const ValueKey('till-key-demo-item-milk')));
        await _settle(tester);
        expect(find.byKey(const ValueKey('till-total')), findsOneWidget);
      });

      for (final offer in const [TillReceiptOffer.share, null]) {
        testWidgets('a till ${offer == null ? 'following its device keeps the receipt shut' : 'set to share opens the receipt as the sale is made'}', (tester) async {
          final drawer = DemoTillDrawer();
          await _frontWith(drawer, 'offer', TillSettingsEdit(receiptOffer: (to: offer)));
          await drawer.openSession('ws-1', requestId: 'o', tillId: 'demo-till-front', floatMinor: 1000);
          await _open(tester, drawer, size);
          for (final key in ['till-key-demo-item-milk', 'till-pay', 'till-cash-exact']) {
            await tester.ensureVisible(find.byKey(ValueKey(key)));
            await tester.pump();
            await tester.tap(find.byKey(ValueKey(key)));
            await _settle(tester);
          }
          expect(find.byKey(const ValueKey('till-receipt')), findsOneWidget, reason: 'the sale is made');
          expect(find.byKey(const ValueKey('counter-receipt')), offer == null ? findsNothing : findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('two open tills: the cashier chooses which one sells', (tester) async {
        final drawer = DemoTillDrawer();
        await drawer.openSession('ws-1', requestId: 'o1', tillId: 'demo-till-front', floatMinor: 1000);
        await drawer.openSession('ws-1', requestId: 'o2', tillId: 'demo-till-market', floatMinor: 1000);
        await _open(tester, drawer, size);
        expect(find.byKey(const ValueKey('till-choose')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('till-choose-demo-till-market')));
        await _settle(tester);
        expect(find.byKey(const ValueKey('till-keys')), findsOneWidget);
      });
    });
  }
}

/// #4631 -- the Demo's front till saved again with [settings], as the till sheet saves it.
Future<void> _frontWith(DemoTillDrawer drawer, String requestId, TillSettingsEdit settings) async {
  final t = (await drawer.tills('ws-1')).firstWhere((t) => t.id == 'demo-till-front');
  await drawer.saveTill('ws-1', requestId: requestId, till: DrawerTillEdit(tillId: t.id, name: t.name, siteId: t.siteId, active: t.active, sellingPlaceId: t.sellingPlaceId, settings: settings));
}
