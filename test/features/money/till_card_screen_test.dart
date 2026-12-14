// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 (CS2, leaf 2) -- the card at the till, through the till screen as a cashier uses it, at 390 and 1440: Card asks
// the terminal for the whole total (the till offers no split of a sale between tenders); an accepted answer makes the
// sale once and the next customer starts clean; a refused one takes nothing, says so and leaves the basket to be paid
// another way; a lost answer is never asked again: the sale waits in the counter's book and the till only offers the
// next customer.
// #4958 -- the keys read the stock again once the sale is made: not on the card's request, not on a refusal, not while
// an answer is lost.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart' show tillDrawerPortProvider;
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// #4958 -- how many times the till read the stock of its keys.
var _stockReads = 0;

Future<DemoTill> _open(WidgetTester tester, Size size) async {
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
  final config = DemoStockConfigCommands('ws-1');
  _stockReads = 0;
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      tillStockProvider.overrideWith((ref, workspaceId) async {
        _stockReads++;
        return const {};
      }),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(DemoStockLedger('ws-1', config))),
      tillPortProvider.overrideWithValue(till),
      tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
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

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// Rings up one oat milk (2.10) and asks the terminal for it.
Future<DemoTill> _askCard(WidgetTester tester, Size size) async {
  final till = await _open(tester, size);
  await _tap(tester, 'till-key-demo-item-milk');
  await _tap(tester, 'till-pay-card');
  return till;
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('Card asks the terminal for the whole total: the till offers no split of a sale', (tester) async {
        await _askCard(tester, size);

        expect(find.text(_en.counterSaleCardAskedTitle('€2.10')), findsOneWidget);
        // one tender for the whole sale: no part payment is offered anywhere on the till
        expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.contains('split')), findsNothing);
        expect(find.byKey(const ValueKey('till-card-accepted')), findsOneWidget);
        expect(find.byKey(const ValueKey('till-card-refused')), findsOneWidget);
        expect(find.byKey(const ValueKey('till-card-unknown')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the keys read the stock again when the card is accepted, not on its request nor on a refusal', (tester) async {
        await _askCard(tester, size);
        final asked = _stockReads;
        await _tap(tester, 'till-card-refused');
        expect(_stockReads, asked, reason: 'a refused card sold nothing');
        await _tap(tester, 'till-pay-card');
        expect(_stockReads, asked, reason: 'asking the terminal moves no stock');
        await _tap(tester, 'till-card-accepted');
        expect(_stockReads, asked + 1, reason: 'the accepted sale took its goods: the keys read the stock once more');
      });

      testWidgets('a lost answer reads no stock until the sale is confirmed', (tester) async {
        await _askCard(tester, size);
        final asked = _stockReads;
        await _tap(tester, 'till-card-unknown');
        expect(_stockReads, asked);
      });

      testWidgets('an accepted card makes the sale once, and the next customer starts clean', (tester) async {
        final till = await _askCard(tester, size);
        await _tap(tester, 'till-card-accepted');

        expect(find.text(_en.tillReceiptNumber('R-00001')), findsOneWidget);
        final book = await till.book('ws-1');
        expect(book.issued, hasLength(1));
        expect(book.waiting, isEmpty);
        await _tap(tester, 'till-next');
        expect(find.text(_en.tillBasketEmpty), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a refused card takes nothing, says so, and the basket can be paid another way', (tester) async {
        final till = await _askCard(tester, size);
        await _tap(tester, 'till-card-refused');

        expect(find.byKey(const ValueKey('till-problem')), findsOneWidget);
        expect(find.byKey(const ValueKey('till-card-asked')), findsNothing);
        expect((await till.book('ws-1')).issued, isEmpty);
        // the basket is still there, and cash pays it
        expect(find.byKey(const ValueKey('till-line-demo-item-milk')), findsOneWidget);
        await _tap(tester, 'till-pay');
        await _tap(tester, 'till-cash-exact');
        expect(find.text(_en.tillReceiptNumber('R-00001')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a lost answer is never asked again: the sale waits in the book, and the till offers the next customer', (tester) async {
        final till = await _askCard(tester, size);
        await _tap(tester, 'till-card-unknown');

        expect(find.byKey(const ValueKey('till-card-waiting')), findsOneWidget);
        expect(find.byKey(const ValueKey('till-card-accepted')), findsNothing);
        expect(find.byKey(const ValueKey('till-card-refused')), findsNothing);
        expect(find.byKey(const ValueKey('till-next')), findsOneWidget);
        final book = await till.book('ws-1');
        expect(book.issued, isEmpty);
        expect(book.waiting.single.openAuthorizations, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    });
  }
}
