// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The list of items as a person reads and uses it: the price with its VAT, the home place only where there is a choice,
// one click that opens the item at its own address, the tick box for the toolbar, and what an empty list offers.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/presentation/stock_item_page.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/stock_items_app.dart';
import 'stock_items_fakes.dart';

final _en = AppLocalizationsEn();

/// The addresses of the app under test.
late GoRouter _router;

const _rates = [
  VatRate(id: 'vat-std', label: 'Standard', percent: 20, isDefault: true),
  VatRate(id: 'vat-red', label: 'Reduced', percent: 5.5),
];

/// The only place of a small shop.
const _main = StockPlaceConfig(
  id: 'p-MAIN',
  revision: 1,
  kind: 'warehouse',
  code: 'MAIN',
  name: '',
  barcode: null,
  parentId: null,
  active: true,
  virtual: false,
);

/// An item nobody gave a price.
final _unpriced = StockRegistryRow(itemId: 'i-Filter', itemName: 'Filter paper', unit: 'piece', onHand: ExactQuantity.parse('1'));

/// The stock's reads with the services that are no items yet.
class _Queries extends FakeItemQueries {
  _Queries(this.candidates);

  final List<StockItem> candidates;

  @override
  Future<List<StockItem>> unstocked(String workspaceId) async => candidates;
}

/// The registry of a business without an item.
class _NoItems extends FakeItemRegistry {
  @override
  Future<StockPage<StockRegistryRow>> page(
    String workspaceId, {
    String? placeId,
    bool noHome = false,
    int limit = 50,
    StockCursor? after,
  }) async => const StockPage(rows: [], complete: true);
}

/// Opens the list at [size] in a business that charges VAT or not ([vat]), with the places of the fakes or [places].
Future<void> _open(
  WidgetTester tester,
  Size size, {
  bool vat = true,
  List<StockPlaceConfig>? places,
  double textScale = 1,
  String at = '/stock/items',
  bool empty = false,
  List<StockItem> candidates = const [],
  Set<WorkspacePermission> held = const {
    WorkspacePermission.viewStock,
    WorkspacePermission.manageStock,
    WorkspacePermission.manageServices,
  },
}) async {
  _router = stockItemsRouter(at: at);
  addTearDown(_router.dispose);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final money = DemoMoney()
    ..services.addAll(const [
      ServiceItem(id: 'i-Wine', workspaceId: 'ws-1', name: 'Wine', priceCents: 1250, active: true),
      ServiceItem(id: 'i-Tea', workspaceId: 'ws-1', name: 'Tea', priceCents: 300, active: true, vatRateId: 'vat-red'),
    ]);
  final standard = standardTestOverrides(money: money);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standard,
        currentWorkspaceProvider.overrideWithValue(
          AsyncData(
            Workspace(
              id: 'ws-1',
              name: 'Shop',
              countryCode: 'FR',
              currencyCode: 'EUR',
              timezone: 'Europe/Paris',
              inviteCode: 'SHOP',
              vatRegime: vat ? 'vat_registered' : 'none',
            ),
          ),
        ),
        vatRatesProvider.overrideWith((ref) async => _rates),
        stockQueriesProvider.overrideWithValue(_Queries(candidates)),
        stockConfigCommandsProvider.overrideWithValue(FakeItemConfig()),
        if (places != null) stockPlaceConfigsProvider.overrideWith((ref, id) async => places),
        stockRegistryProvider.overrideWithValue(empty ? _NoItems() : FakeItemRegistry(money: money, extra: [_unpriced])),
        stockCodeResolverProvider.overrideWithValue(FakeItemResolver()),
        myPermissionsProvider.overrideWithValue(held),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement}),
      ],
      child: MaterialApp.router(
        theme: DeskiloTheme.light(animations: false),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery.withClampedTextScaling(minScaleFactor: textScale, maxScaleFactor: textScale, child: child!),
        routerConfig: _router,
      ),
    ),
  );
  await settleStock(tester);
}

/// Every text of the row [key], one after the other.
String _said(WidgetTester tester, String key) => tester
    .widgetList<Text>(find.descendant(of: find.byKey(ValueKey('stock-item-$key')), matching: find.byType(Text)))
    .map((t) => t.data ?? '')
    .join(' | ');

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    final desk = width >= 1000;
    testWidgets('at $width px a price says its VAT, the rate of the item or the standard one', (tester) async {
      await _open(tester, Size(width, 900));
      if (desk) {
        expect(find.text(_en.stockItemFormPriceVat.toUpperCase()), findsOneWidget);
        expect(find.text(_en.stockItemFactVat.toUpperCase()), findsOneWidget);
      }
      expect(_said(tester, 'i-Wine'), allOf(contains('€12.50'), contains('20')));
      expect(_said(tester, 'i-Tea'), allOf(contains('€3.00'), contains('5.5')));
      expect(_said(tester, 'i-Filter'), isNot(contains('€')), reason: 'no price is no zero');
      expect(_said(tester, 'i-Filter'), contains(_en.stockItemAttentionNoPrice));
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width px a business that charges no VAT reads a price and no rate', (tester) async {
      await _open(tester, Size(width, 900), vat: false);
      if (desk) {
        expect(find.text(_en.servicesPrice.toUpperCase()), findsOneWidget);
        expect(find.text(_en.stockItemFactVat.toUpperCase()), findsNothing);
      }
      expect(_said(tester, 'i-Wine'), allOf(contains('€12.50'), isNot(contains('VAT'))));
    });

    testWidgets('at $width px no home place is said only where a second place exists, and is no warning', (tester) async {
      await _open(tester, Size(width, 900));
      expect(_said(tester, 'i-Tea'), contains(_en.stockRegistryNoHome));
      expect(find.byKey(const ValueKey('stock-item-badge-i-Tea')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, Size(width, 900), places: const [_main]);
      expect(_said(tester, 'i-Tea'), isNot(contains(_en.stockRegistryNoHome)));
    });
  }

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at $width px one click opens the item at its own address, and back closes it', (tester) async {
      await _open(tester, Size(width, 900));
      String address() => _router.routerDelegate.currentConfiguration.last.matchedLocation;
      await openStockItem(tester, 'i-Wine');
      expect(find.byKey(const ValueKey('stock-item-page-i-Wine')), findsOneWidget);
      expect(address(), '/stock/items/i-Wine');
      await tester.binding.handlePopRoute();
      await settleStock(tester);
      expect(find.byType(StockItemPage), findsNothing);
      expect(address(), '/stock/items');
    });

    testWidgets('at $width px a link opens the same item', (tester) async {
      await _open(tester, Size(width, 900), at: '/stock/items/i-Tea');
      expect(find.byKey(const ValueKey('stock-item-page-i-Tea')), findsOneWidget);
    });
  }

  for (final width in [390.0, 1440.0]) {
    testWidgets('at $width px an empty list offers the first item, and the form opens at once', (tester) async {
      await _open(tester, Size(width, 900), empty: true);
      expect(find.text(_en.stockItemsEmpty), findsOneWidget);
      final add = find.byKey(const ValueKey('stock-items-empty-add'));
      expect(tester.getSize(add).height, greaterThanOrEqualTo(48));
      await tester.tap(add);
      await settleStock(tester);
      expect(find.byKey(const ValueKey('stock-item-add-dialog')), findsNothing, reason: 'there is nothing to choose');
      expect(find.byKey(const ValueKey('stock-new-item-name')), findsOneWidget);
    });

    testWidgets('at $width px a service that can become an item is offered, and Cancel leaves', (tester) async {
      await _open(tester, Size(width, 900), empty: true, candidates: const [StockItem(id: 's-Mug', name: 'Mug', unit: 'piece')]);
      await tester.tap(find.byKey(const ValueKey('stock-items-empty-add')));
      await settleStock(tester);
      expect(find.byKey(const ValueKey('stock-item-candidate-s-Mug')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('stock-item-add-cancel')));
      await settleStock(tester);
      expect(find.byKey(const ValueKey('stock-item-add-dialog')), findsNothing);
      expect(find.byKey(const ValueKey('stock-new-item-name')), findsNothing);
    });

    testWidgets('at $width px who may only look reads the sentence and no button', (tester) async {
      await _open(tester, Size(width, 900), empty: true, held: const {WorkspacePermission.viewStock});
      expect(find.text(_en.stockItemsEmpty), findsOneWidget);
      expect(find.byKey(const ValueKey('stock-items-empty-add')), findsNothing);
    });
  }

  testWidgets('at 390 px and twice the text size nothing overflows', (tester) async {
    await _open(tester, const Size(390, 900), textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
