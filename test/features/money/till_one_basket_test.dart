// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4872, #4820 -- the Demo's front counter as a cashier finds it, on a phone and on a desk: one basket (the layout's
// cell holds the till's whole basket), the total and Take cash on the screen without scrolling, keys that say their
// price and that a weighed item is weighed, a cash window whose exact amount says its sum, and a sold sale whose pay
// keys rest until the next customer.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/providers/money_providers.dart'
    show servicesProvider;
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
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _settle(tester);
}

/// A key of the layout, by its words: a button (a name is also a line of the basket in the layout's basket cell).
Finder _key(String label) => find.descendant(
  of: find.byKey(const ValueKey('till-layout-keys')),
  matching: find.widgetWithText(FilledButton, label),
);

Future<void> _openFront(
  WidgetTester tester,
  Size size, {
  DemoTillLayouts? layouts,
}) async {
  final drawer = DemoTillDrawer();
  await tester.runAsync(
    () => drawer.openSession(
      'ws-1',
      requestId: 'open-front',
      tillId: 'demo-till-front',
      floatMinor: 10000,
    ),
  );
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(
        DemoStockQueries(
          DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1')),
        ),
      ),
      tillPortProvider.overrideWithValue(
        DemoTill(
          country: 'FR',
          currency: 'EUR',
          vatPercent: 20,
          drawer: drawer,
        ),
      ),
      tillDrawerPortProvider.overrideWithValue(drawer),
      tillSessionsEnabledProvider.overrideWithValue(true),
      tillLayoutPortProvider.overrideWithValue(
        layouts ?? (DemoTillLayouts()..seed()),
      ),
      tillLayoutsOnProvider.overrideWithValue(true),
      // the business's price of the mugs (#4874 adds the Demo's shop goods to its services)
      servicesProvider.overrideWith(
        (ref) async => const [
          ServiceItem(
            id: 'demo-item-mugs',
            workspaceId: 'ws-1',
            name: 'Mugs',
            priceCents: 1200,
            active: true,
          ),
        ],
      ),
    ],
  );
  await _settle(tester);
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets(
      'at ${size.width.toInt()}: one basket, the total and Take cash on the screen, keys that say their price',
      (tester) async {
        await _openFront(tester, size);
        expect(find.byKey(const ValueKey('till-layout-keys')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('till-basket')),
          findsOneWidget,
          reason: '#4872: one basket',
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('till-layout-keys')),
            matching: find.byKey(const ValueKey('till-basket')),
          ),
          findsOneWidget,
          reason: "the basket is the layout's basket cell",
        );
        final pay = tester.getRect(_key(_en.tillPayCash));
        expect(
          pay.bottom,
          lessThanOrEqualTo(size.height),
          reason: '#4872: Take cash without scrolling',
        );
        expect(
          find.byKey(const ValueKey('till-key-weighed-demo-item-beans')),
          findsOneWidget,
          reason: '#4820: weighed',
        );
        expect(
          find.byKey(const ValueKey('till-key-price-demo-item-mugs')),
          findsOneWidget,
          reason: '#4820: a price',
        );
        expect(
          tester.takeException(),
          isNull,
          reason: 'nothing spills out of a key or a basket line',
        );
      },
    );

    testWidgets(
      'at ${size.width.toInt()}: the exact amount says its sum; a sold sale takes no other payment',
      (tester) async {
        await _openFront(tester, size);
        await _tap(tester, _key('Oat milk'));
        await _tap(tester, _key(_en.tillPayCash));
        final exact = find.byKey(const ValueKey('till-cash-exact'));
        expect(
          find.descendant(
            of: exact,
            matching: find.textContaining(_en.tillCashExactAmount('').trim()),
          ),
          findsOneWidget,
        );
        expect(find.text(_en.tillCashQuick), findsOneWidget);
        await _tap(tester, exact);
      expect(
        find.byKey(const ValueKey('till-layout-change')),
        findsNothing,
        reason: '#4820: the exact amount gives no change, and none is said',
      );

        expect(
          tester.widget<FilledButton>(_key(_en.tillPayCash)).onPressed,
          isNull,
          reason: '#4820: sold',
        );
        expect(
          find.byKey(const ValueKey('till-next')),
          findsNothing,
          reason: "#4820: the layout's Next customer only",
        );
        await _tap(tester, _key(_en.tillNextCustomer));
        expect(find.byKey(const ValueKey('till-basket')), findsOneWidget);
      },
    );
  }

  testWidgets(
    'a layout whose category pages key no item says so, and where items and their keys are added',
    (tester) async {
      TillGrid grid(List<TillCell> cells) =>
          TillGrid(cols: 4, rows: 8, cells: cells);
      final bare = TillLayout(
        name: 'Bare',
        pages: [
          TillPage(
            name: 'Sale',
            grids: {
              TillLayoutSize.phone: grid([
                TillCell(
                  kindWire: TillWidgetKind.categoryKey.wire,
                  col: 0,
                  row: 0,
                  params: tillCategoryKeyParams(1, 'Drinks'),
                ),
              ]),
            },
          ),
          TillPage(
            name: 'Drinks',
            grids: {TillLayoutSize.phone: grid(const [])},
          ),
        ],
      );
      final layouts = DemoTillLayouts();
      await tester.runAsync(() async {
        final v = await layouts.save(
          'ws-1',
          requestId: 'bare-save',
          tillId: 'demo-till-front',
          layout: bare,
          expectedVersion: 0,
        );
        await layouts.publish(
          'ws-1',
          requestId: 'bare-publish',
          tillId: 'demo-till-front',
          expectedVersion: v,
        );
      });
      await _openFront(tester, const Size(390, 844), layouts: layouts);
      expect(
        find.byKey(const ValueKey('till-layout-keys')),
        findsOneWidget,
        reason: 'the layout sells by its category key',
      );
      expect(
        find.text(_en.tillLayoutNothingToSell),
        findsOneWidget,
        reason: '#4820: said, with where to add',
      );
    },
  );
}
