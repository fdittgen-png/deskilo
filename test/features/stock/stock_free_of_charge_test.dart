// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a list says of the price of an item: the amount, "Free of charge" for a 0 somebody entered, and "Not sold" for an
// item that is not. The filter "Free of charge" keeps the active items that are sold for nothing, also when they stand on
// a later page of the registry, and it has an address.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/i18n/item_price.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/stock_items_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;
import 'stock_items_fakes.dart';

final _en = AppLocalizationsEn();

Finder _key(String key) => find.byKey(ValueKey(key));

/// Goods of the catalogue at [cents].
ServiceItem _goods(String id, int cents, {bool sold = true, bool active = true}) =>
    ServiceItem(id: id, workspaceId: 'ws-1', name: id, priceCents: cents, active: active, stockable: true, sellable: sold);

/// The row of the registry for [id] at [cents].
StockRegistryRow _row(String id, int cents) =>
    StockRegistryRow(itemId: id, itemName: id, unit: 'piece', onHand: ExactQuantity.parse('1'), priceCents: cents);

/// Opens the list at [at] in a window of [size]; the registry answers one row a page when [paged].
Future<void> _open(WidgetTester tester, String at, {Size size = const Size(1440, 900), String locale = 'en', bool paged = false}) async {
  final router = stockItemsRouter(at: at);
  addTearDown(router.dispose);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final money = DemoMoney()
    ..services.addAll([
      _goods('i-Wine', 1250), _goods('i-Tea', 300), _goods('Cloths', 0, sold: false), _goods('Flyer', 0), _goods('Old flyer', 0, active: false),
    ]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money),
        currentWorkspaceProvider.overrideWithValue(
          const AsyncData(
            Workspace(
              id: 'ws-1', name: 'Shop', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'SHOP',
              vatRegime: 'vat_registered',
            ),
          ),
        ),
        stockQueriesProvider.overrideWithValue(FakeItemQueries()),
        stockConfigCommandsProvider.overrideWithValue(FakeItemConfig()),
        stockRegistryProvider.overrideWithValue(
          FakeItemRegistry(money: money, paged: paged, extra: [_row('Cloths', 0), _row('Flyer', 0), _row('Old flyer', 0)]),
        ),
        stockCodeResolverProvider.overrideWithValue(FakeItemResolver()),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewStock, WorkspacePermission.manageStock}),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement}),
      ],
      child: MaterialApp.router(
        theme: DeskiloTheme.light(animations: false),
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery.withClampedTextScaling(minScaleFactor: 1.3, maxScaleFactor: 1.3, child: child!),
        routerConfig: router,
      ),
    ),
  );
  await settleStock(tester);
}

/// Every text of the row [id], one after the other.
String _said(WidgetTester tester, String id) => tester
    .widgetList<Text>(find.descendant(of: _key('stock-item-$id'), matching: find.byType(Text)))
    .map((t) => t.data ?? '')
    .join(' | ');

void main() {
  setUpAll(loadRealFonts);

  test('a price is an amount, "Free of charge" for 0, and nothing for an item that is not sold', () {
    String amount(int cents) => '${cents / 100} EUR';
    expect(ItemPrice.words(_en, 250, amount), '2.5 EUR');
    expect(ItemPrice.words(_en, 0, amount), 'Free of charge');
    expect(ItemPrice.words(_en, 0, amount, sold: false), isNull);
    expect(ItemPrice.cell(_en, 900, amount, sold: false), 'Not sold');
  });

  for (final (width, locale) in [(390.0, 'en'), (390.0, 'de'), (768.0, 'de'), (1440.0, 'de')]) {
    testWidgets('${width.round()} wide in $locale: the list says what is free, and names no price of what is not sold', (tester) async {
      final l = await AppLocalizations.delegate.load(Locale(locale));
      await _open(tester, '/stock/items', size: Size(width, 1600), locale: locale);
      expect(_said(tester, 'Flyer'), contains(l.itemPriceFree));
      expect(_said(tester, 'Flyer'), isNot(contains('0.00')));
      expect(_said(tester, 'Cloths'), isNot(contains(l.itemPriceFree)));
      if (width > 1000) expect(_said(tester, 'Cloths'), contains(l.itemPriceNotSold));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the filter keeps the active items sold for nothing; "All items" brings the others back', (tester) async {
    await _open(tester, '/stock/items');
    await tester.tap(_key('stock-registry-free'));
    await settleStock(tester);
    expect(_key('stock-item-Flyer'), findsOneWidget);
    for (final other in ['i-Wine', 'Cloths', 'Old flyer']) {
      expect(_key('stock-item-$other'), findsNothing, reason: other);
    }
    await tester.tap(_key('stock-registry-all'));
    await settleStock(tester);
    expect(_key('stock-item-i-Wine'), findsOneWidget);
  });

  testWidgets('its address opens it, and it looks through the later pages before it says there is none', (tester) async {
    await _open(tester, '/stock/items?free=1', paged: true);
    await settleStock(tester);
    await settleStock(tester);
    expect(_key('stock-item-Flyer'), findsOneWidget);
    expect(_key('stock-item-i-Wine'), findsNothing);
    expect(_key('stock-items-empty'), findsNothing);
  });
}
