// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4574 -- a weighed item sold by price: the cashier types the amount the customer asks for, the till shows the exact
// weight it gives and rings that weight up, the line holding the amount asked; an amount no weight comes to exactly says
// the amount the weight gives, and an amount not above zero is said under its field and rings up nothing.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/till_line.dart';
import 'package:deskilo/features/money/presentation/till_weigh_dialog.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show servicesProvider;
import 'package:deskilo/features/money/providers/till_drawer_providers.dart' show tillDrawerPortProvider;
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

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

Future<void> _openTill(WidgetTester tester, Size size) async {
  final ledger = DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1'));
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(ledger)),
      tillPortProvider.overrideWithValue(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)),
      tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
      // the beans' price a kilogram, the one the key offers to sell by
      servicesProvider.overrideWith((ref) async => [const ServiceItem(id: 'demo-item-beans', workspaceId: 'ws-1', name: 'Coffee beans', priceCents: 2400, active: true)]),
    ],
  );
  await _settle(tester);
}

/// The weigh dialog alone over [priceMinor], answering into [answer].
Future<void> _openDialog(WidgetTester tester, int priceMinor, void Function(TillWeighed?) answer) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        key: const ValueKey('open'),
        onPressed: () async => answer(await showTillWeighDialog(context, current: const TillLine(itemId: 'i', name: 'Saffron', quantity: '', unit: 'kg'), priceMinor: priceMinor)),
        child: const Text('open'),
      ),
    ),
    overrides: standardTestOverrides(),
  );
  await _tap(tester, 'open');
  await _tap(tester, 'till-weigh-by-price');
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} the amount asked gives the exact weight, rung up with the amount asked', (tester) async {
      await _openTill(tester, size);
      await _tap(tester, 'till-key-demo-item-beans');
      await _tap(tester, 'till-weigh-by-price');
      await tester.enterText(find.byKey(const ValueKey('till-asked')), '5,00');
      await _settle(tester);
      // 5.00 of beans at 24.00 a kilogram
      expect(find.text(_en.tillAskedGives('0.2083 kg')), findsOneWidget);
      expect(find.byKey(const ValueKey('till-asked-rounded')), findsNothing, reason: 'that weight comes to 5.00 exactly');
      await _tap(tester, 'till-quantity-confirm');
      expect(find.textContaining('0.2083 kg'), findsOneWidget);
      expect(find.textContaining(_en.tillAskedLine('€5.00')), findsOneWidget);
      expect(find.textContaining('5.00'), findsWidgets);
    });
  }

  testWidgets('an amount no weight comes to exactly says what the weight gives', (tester) async {
    TillWeighed? got;
    await _openDialog(tester, 30000000, (w) => got = w);
    await tester.enterText(find.byKey(const ValueKey('till-asked')), '1');
    await _settle(tester);
    expect(find.text(_en.tillAskedGives('0.000003 kg')), findsOneWidget);
    expect(find.byKey(const ValueKey('till-asked-rounded')), findsOneWidget);
    await _tap(tester, 'till-quantity-confirm');
    expect(got, (typed: '0.000003', askedMinor: 100));
  });

  testWidgets('an amount not above zero is said under its field and answers nothing', (tester) async {
    TillWeighed? got;
    var answered = false;
    await _openDialog(tester, 2400, (w) {
      answered = true;
      got = w;
    });
    await tester.enterText(find.byKey(const ValueKey('till-asked')), '0');
    await _tap(tester, 'till-quantity-confirm');
    expect(find.text(_en.tillAskedInvalid), findsOneWidget);
    expect(answered, isFalse);
    expect(got, isNull);
  });
}
