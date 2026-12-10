// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 (CS4) -- the till serves a basket in few taps and to everyone: a five-line basket with one weighed line reaches
// the tender in a counted number of taps, pinned so it can only fall (Lead decision, 1 Dec: "served in seconds" as
// interactions); an item the counter has no price for is refused in words and nothing can be paid; and the till meets
// Flutter's accessibility guidelines on a phone (labelled and large-enough tap targets, readable contrast); the basket,
// the quick keys, a weighed line and the cash tender each carry the help symbol of their own section of "Till".
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart' show tillDrawerPortProvider;
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The taps from an empty basket to the tender of the five-line basket below, today. Never raised: a change that takes
/// more taps is a slower till; one that takes fewer lowers this number in the same change.
const int _tapsToTender = 7;

/// The Demo shop's items, and one the counter has no price for.
class _WithUnpriced extends DemoStockQueries {
  // ignore: use_super_parameters, the super parameter is private and cannot be named here
  _WithUnpriced(DemoStockLedger ledger) : super(ledger);

  @override
  Future<List<StockItem>> items(String workspaceId) async =>
      [...await super.items(workspaceId), const StockItem(id: 'demo-item-wrap', name: 'Gift wrap', unit: 'piece')];
}

Future<DemoTill> _open(WidgetTester tester, Size size) async {
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(_WithUnpriced(DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1')))),
      tillPortProvider.overrideWithValue(till),
      tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
      stockScanningProvider.overrideWithValue(true),
    ],
  );
  await _settle(tester);
  return till;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

var _taps = 0;

Future<void> _tap(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  // the keys are a lazily built grid: on a phone the last ones are scrolled to
  if (f.evaluate().isEmpty) {
    final grid = find.ancestor(of: find.byKey(const ValueKey('till-key-demo-item-milk')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(f, 200, scrollable: grid);
  }
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  _taps++;
  await _settle(tester);
}

void main() {
  testWidgets('a five-line basket with one weighed line reaches the tender in a counted number of taps', (tester) async {
    await _open(tester, const Size(1024, 768));
    _taps = 0;
    await _tap(tester, 'till-key-demo-item-milk');
    await _tap(tester, 'till-key-demo-item-mugs');
    await _tap(tester, 'till-key-demo-item-syrup');
    await _tap(tester, 'till-key-demo-item-cable');
    // the weighed line: its key, the weight typed (no tap), its confirmation
    await _tap(tester, 'till-key-demo-item-beans');
    await tester.enterText(find.byKey(const ValueKey('till-quantity')), '0.350');
    await _tap(tester, 'till-quantity-confirm');
    await _tap(tester, 'till-pay');

    expect(find.byKey(const ValueKey('till-cash-given')), findsOneWidget, reason: 'the tender is reached');
    expect(_taps, _tapsToTender,
        reason: 'taps from an empty basket to the tender: up is a slower till; down is written in _tapsToTender in the same change');
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} an item the counter has no price for is refused in words, and nothing can be paid or sold', (tester) async {
      final till = await _open(tester, size);
      await _tap(tester, 'till-key-demo-item-wrap');

      // the line stays for the cashier to take out, the refusal is said, and nothing can be paid
      expect(find.byKey(const ValueKey('till-problem')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('till-pay'))).onPressed, isNull);
      expect((await till.book('ws-1')).issued, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('on a phone the till meets the accessibility guidelines: labelled, large-enough tap targets and readable text', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, const Size(390, 844));
    await _tap(tester, 'till-key-demo-item-milk');

    expect(find.bySemanticsLabel(RegExp('Oat milk')), findsWidgets, reason: 'a key is read by its item');
    expect(find.bySemanticsLabel(RegExp(_en.tillScanLabel)), findsWidgets, reason: 'the scan field is read by its label');
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  });
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} the basket, the quick keys, a weighed line and the cash tender each open their own help', (tester) async {
      await _open(tester, size);
      Iterable<String?> anchors() => tester.widgetList<HelpDot>(find.byType(HelpDot, skipOffstage: false)).map((d) => d.anchor);
      expect(anchors(), containsAll([MoneyHelpAnchor.moneyTill, MoneyHelpAnchor.moneyTillBasket, MoneyHelpAnchor.moneyTillKeys]));

      await _tap(tester, 'till-key-demo-item-beans');
      expect(anchors(), contains(MoneyHelpAnchor.moneyTillWeighed), reason: 'the weight asked of a weighed item');
      await tester.enterText(find.byKey(const ValueKey('till-quantity')), '0.350');
      await _tap(tester, 'till-quantity-confirm');
      expect(anchors(), isNot(contains(MoneyHelpAnchor.moneyTillWeighed)));

      await _tap(tester, 'till-pay');
      expect(anchors(), contains(MoneyHelpAnchor.moneyTillPay), reason: 'the cash tender');
      expect(tester.takeException(), isNull);
    });
  }
}
