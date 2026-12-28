// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the Saturday morning on the Demo's "Bakery counter", laid out from the Bakery template with a keypad and a
// calculator, through the till screen at the desk: the first customer takes two oat milks from their key; the second
// 0.350 kg of beans typed on the layout's keypad before the beans key; the third two syrups whose quantity is worked out
// on the calculator and pushed onto the line. Each is paid in cash and followed by the next; three receipts are made,
// with the quantities sold. The layout's own Take cash and Take card keys are then the only ones: the basket beside it
// leaves its buttons out, at the desk and on the phone, and its total where the layout shows one (#4693); a till without
// a layout keeps the basket's.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/features/money/domain/till_layout.dart' show TillWidgetKind;
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'till_phone_harness.dart' show closeTillKeypad, openTillTool;

final _en = AppLocalizationsEn();

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _settle(tester);
}

Future<void> _key(WidgetTester tester, String key) => _tap(tester, find.byKey(ValueKey(key)));

/// The key of the bakery layout that sells [label].
// #4872 -- the layout's basket cell holds the till's basket, so a name is also a line there: the key is the button
Finder _item(String label) =>
    find.descendant(of: find.byKey(const ValueKey('till-layout-keys')), matching: find.widgetWithText(FilledButton, label));

Future<void> _payExactAndNext(WidgetTester tester, String receipt) async {
  await _tap(tester, _item(_en.tillPayCash));
  await _key(tester, 'till-cash-exact');
  expect(find.text(_en.tillReceiptNumber(receipt)), findsOneWidget);
  // #4820 -- one Next customer: the layout holds the key, so the sold basket offers none of its own
  expect(find.byKey(const ValueKey('till-next')), findsNothing);
  await _tap(tester, _item(_en.tillNextCustomer));
}

/// The till screen on the Demo's Bakery counter at [size], its layout shown when [layouts] is on.
Future<DemoTill> _openBakery(WidgetTester tester, {Size size = const Size(1440, 900), bool layouts = true}) async {
  final drawer = DemoTillDrawer();
  await tester.runAsync(() => drawer.openSession('ws-1', requestId: 'open-bakery', tillId: demoBakeryTill, floatMinor: 15000));
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, drawer: drawer);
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
    ],
  );
  await _settle(tester);
  return till;
}

void main() {
  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()} wide the layout\'s Take cash and Take card are the only ones', (tester) async {
      await _openBakery(tester, size: size);
      expect(find.byKey(const ValueKey('till-layout-keys')), findsOneWidget);
      expect(find.text(_en.tillPayCash), findsOneWidget);
      expect(_item(_en.tillLayoutFnCard), findsOneWidget);
      expect(find.text(_en.counterSalePayCard), findsNothing);
      expect(find.byKey(const ValueKey('till-pay')), findsNothing);
      expect(find.byKey(const ValueKey('till-pay-card')), findsNothing);

      // #4693 -- the total shows once, in the layout's cell; the lines stay the side basket's to change
      await _tap(tester, _item('Oat milk'));
      expect(find.byKey(const ValueKey('till-layout-total')), findsOneWidget);
      expect(find.byKey(const ValueKey('till-total')), findsNothing);
      expect(find.descendant(of: find.byKey(const ValueKey('till-basket')), matching: find.text('Oat milk')), findsOneWidget);
    });
  }

  testWidgets('a till without a layout is paid from the basket\'s Take cash and Take card', (tester) async {
    await _openBakery(tester, layouts: false);
    expect(find.byKey(const ValueKey('till-layout-keys')), findsNothing);
    expect(find.byKey(const ValueKey('till-pay')), findsOneWidget);
    expect(find.byKey(const ValueKey('till-pay-card')), findsOneWidget);
    expect(find.text(_en.tillPayCash), findsOneWidget);
    await _tap(tester, find.descendant(of: find.byKey(const ValueKey('till-keys')), matching: find.text('Oat milk')));
    expect(find.byKey(const ValueKey('till-total')), findsOneWidget);
  });

  testWidgets('the Saturday morning on the Bakery counter: item keys, the keypad and the calculator, three customers paid in cash', (tester) async {
    final till = await _openBakery(tester);
    expect(find.byKey(const ValueKey('till-layout-keys')), findsOneWidget, reason: 'the bakery counter sells from its layout');

    // the first customer: two oat milks from their key
    await _tap(tester, _item('Oat milk'));
    await _tap(tester, _item('Oat milk'));
    await _payExactAndNext(tester, 'R-00001');

    // the second: 0.350 kg of beans typed on the layout's keypad, then the beans key
    await openTillTool(tester, TillWidgetKind.keypad);
    for (final k in ['0', '.', '3', '5', '0']) {
      await _key(tester, 'till-keypad-$k');
    }
    await closeTillKeypad(tester);
    await _tap(tester, _item('Coffee beans'));
    await _payExactAndNext(tester, 'R-00002');

    // the third: a syrup, then 1 + 1 on the calculator pushed onto its line as the quantity
    await _tap(tester, _item('Syrup'));
    await openTillTool(tester, TillWidgetKind.calculator);
    for (final k in ['1', 'add', '1', 'equals']) {
      await _key(tester, 'till-calc-$k');
    }
    await _key(tester, 'till-calc-push');
    await _payExactAndNext(tester, 'R-00003');

    final sold = (await till.book('ws-1')).issued;
    String quantityOf(String label) => sold.expand((r) => r.lines).firstWhere((l) => l.label == label).quantity;
    expect(sold, hasLength(3));
    expect(quantityOf('Oat milk'), '2');
    expect(quantityOf('Coffee beans'), '0.35');
    expect(quantityOf('Syrup'), '2');
    expect(tester.takeException(), isNull);
  });
}
