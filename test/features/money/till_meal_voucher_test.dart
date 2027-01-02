// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A café's till, on a phone and at a desk: the coffee has a key although nobody counts it, a meal voucher pays its part and
// the rest is paid in cash, and the receipt names both. Nothing is given back as change on a voucher, a voucher that pays all
// of it ends the sale, and a business that takes none sees no key for it.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_registry.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  // the keys of a phone's till are built as they are scrolled to
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(f, 80, scrollable: find.descendant(of: _key('till-keys'), matching: find.byType(Scrollable)).first);
  }
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _settle(tester);
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The till of a café at [size]; it takes vouchers where [vouchers] is on, and shows its layout where [layouts] is.
Future<DemoTill> _open(WidgetTester tester, Size size, {bool vouchers = true, bool layouts = false}) async {
  final drawer = DemoTillDrawer();
  await tester.runAsync(() => drawer.openSession('ws-1', requestId: 'open', tillId: demoBakeryTill, floatMinor: 15000));
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, drawer: drawer)
    ..mealVouchers = (() => vouchers)
    ..madePrice = ((id) => id == 'service-coffee' ? 150 : null);
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1')))),
      tillPortProvider.overrideWithValue(till),
      tillDrawerPortProvider.overrideWithValue(drawer),
      tillSessionsEnabledProvider.overrideWithValue(true),
      tillLayoutPortProvider.overrideWithValue(DemoTillLayouts()..seed()),
      tillLayoutsOnProvider.overrideWithValue(layouts),
      counterMealVouchersProvider.overrideWith((ref, workspaceId) => vouchers),
    ],
  );
  await _settle(tester);
  return till;
}

/// The tenders of the last receipt, by their kind.
Future<Map<TenderKind, int>> _paid(DemoTill till) async => {
  for (final t in (await till.book('ws-1')).issued.first.tenders) t.tenderKind: t.amountMinor,
};

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()} wide', () {
      testWidgets('a coffee and a mug, partly by voucher and the rest in cash: one receipt keeps both', (tester) async {
        final till = await _open(tester, size);
        await _tap(tester, _key('till-key-service-coffee'));
        await _tap(tester, _key('till-key-demo-item-mugs'));
        final total = 150 + DemoStockRegistry.catalogue['demo-item-mugs']!.$2;

        await _tap(tester, _key('till-pay-voucher'));
        await tester.enterText(_key('till-voucher-worth'), '1.00');
        await _tap(tester, _key('till-voucher-confirm'));
        expect(find.text(_en.tillVoucherPays('€1.00')), findsOneWidget);
        expect(find.text(_en.tillLeftToPay('€${((total - 100) / 100).toStringAsFixed(2)}')), findsOneWidget);

        await _tap(tester, _key('till-pay'));
        await _tap(tester, _key('till-cash-exact'));
        expect(await _paid(till), {TenderKind.mealVoucher: 100, TenderKind.cash: total - 100});
        expect(tester.takeException(), isNull);
      });

      testWidgets('no change on a voucher: more than the total is said at the field; taken out, the whole is due again', (tester) async {
        final till = await _open(tester, size);
        await _tap(tester, _key('till-key-service-coffee'));
        await _tap(tester, _key('till-pay-voucher'));
        await tester.enterText(_key('till-voucher-worth'), '9');
        await _tap(tester, _key('till-voucher-confirm'));
        expect(find.text(_en.tillVoucherTooMuch('€1.50')), findsOneWidget);
        await tester.enterText(_key('till-voucher-worth'), '0.50');
        await _tap(tester, _key('till-voucher-confirm'));
        expect(find.text(_en.tillLeftToPay('€1.00')), findsOneWidget);
        await _tap(tester, _key('till-voucher-remove'));
        expect(_key('till-voucher-pays'), findsNothing);

        // a voucher over the whole amount ends the sale, with nothing left to pay
        await _tap(tester, _key('till-pay-voucher'));
        await _tap(tester, _key('till-voucher-exact'));
        expect(await _paid(till), {TenderKind.mealVoucher: 150});
        expect(tester.takeException(), isNull);
      });

      testWidgets('a business that takes no vouchers sees no key; one with a laid-out till has it beside the basket', (tester) async {
        await _open(tester, size, vouchers: false);
        await _tap(tester, _key('till-key-service-coffee'));
        expect(_key('till-pay-voucher'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await _open(tester, size, layouts: true);
        await _tap(tester, find.descendant(of: _key('till-layout-keys'), matching: find.widgetWithText(FilledButton, 'Oat milk')));
        expect(_key('till-pay-voucher'), findsOneWidget);
        await _tap(tester, _key('till-pay-voucher'));
        await _tap(tester, _key('till-voucher-exact'));
        expect(tester.takeException(), isNull);
      });
    });
  }
}
