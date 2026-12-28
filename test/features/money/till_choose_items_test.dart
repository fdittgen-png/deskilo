// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Choose items: the till without an item to sell has the button that changes it. The list says what is on sale, only the
// person changes a tick, and the till shows the keys without being left.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/providers/goods_form_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/presentation/choose_items_sheet.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _sizes = [Size(390, 844), Size(768, 1024), Size(1440, 900)];
const _till = DrawerTill(id: 'till-1', name: 'Front', active: true);
const _choose = ValueKey('till-choose-items');
const _save = ValueKey('choose-items-save');

/// An item of the shop.
SaleItem _item(String id, String name, {int price = 350, bool sold = false, bool sizes = false, int revision = 1}) =>
    SaleItem(id: id, name: name, priceCents: price, sellable: sold, hasVariants: sizes, revision: revision);

/// What the business has on sale: one list for the till and for the choice, as on the server.
class _Shop implements ItemsOnSale {
  _Shop(List<SaleItem> items) : goods = [...items];

  List<SaleItem> goods;

  /// Each save that arrived: its changes and its request.
  final List<(List<SaleChange>, String)> saves = [];

  /// Thrown by the next save instead of an answer.
  Object? fails;

  @override
  Future<List<SaleItem>> items(String workspaceId) async => goods;

  @override
  Future<void> save(String workspaceId, List<SaleChange> changes, String requestId) async {
    saves.add((changes, requestId));
    final failure = fails;
    fails = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    final to = {for (final c in changes) c.itemId: c.sellable};
    goods = [
      for (final i in goods)
        _item(i.id, i.name, price: i.priceCents, sizes: i.hasVariants, sold: to[i.id] ?? i.sellable, revision: i.revision + (to.containsKey(i.id) ? 1 : 0)),
    ];
  }
}

/// A shop whose items cannot be read.
class _Unread extends _Shop {
  _Unread() : super(const []);

  @override
  Future<List<SaleItem>> items(String workspaceId) => Future.error(Exception('no connection'));
}

/// The till's read of the same goods.
class _Stock extends DemoStockQueries {
  // ignore: use_super_parameters, the super parameter is private and cannot be named here
  _Stock(DemoStockLedger ledger, this.shop) : super(ledger);

  final _Shop shop;

  @override
  Future<List<StockItem>> items(String workspaceId) async => [
    for (final i in shop.goods) StockItem(id: i.id, name: i.name, unit: 'piece', sellable: i.sellable, hasVariants: i.hasVariants),
  ];
}

/// Opens the till of [shop]; with [pages] over that published layout, and with [manages] for a person who may change items.
Future<void> _open(WidgetTester tester, _Shop shop, {Size size = const Size(390, 844), List<TillPage>? pages, bool manages = true, double? text, NewGoodsForm? newItem}) async {
  final store = DemoTillLayouts(items: {for (final i in shop.goods) i.id});
  if (pages != null) {
    final v = await store.save('ws-1', requestId: 'r1', tillId: _till.id, layout: TillLayout(name: 'Front', pages: pages), expectedVersion: 0);
    await store.publish('ws-1', requestId: 'r2', tillId: _till.id, expectedVersion: v);
  }
  final drawer = DemoTillDrawer(tills: [_till]);
  await drawer.openSession('ws-1', requestId: 'o', tillId: _till.id, floatMinor: 0);
  await pumpApp(
    tester,
    newItem == null
        ? const TillRoute()
        // the app's own form is wired already; the page reads this one in its place
        : ProviderScope(overrides: [newGoodsFormProvider.overrideWithValue(newItem)], child: const TillRoute()),
    size: size, textScale: text,
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue({
        WorkspacePermission.issueInvoices,
        if (manages) ...{WorkspacePermission.manageStock, WorkspacePermission.configureTill},
      }),
      itemsOnSaleProvider.overrideWithValue(shop),
      stockQueriesProvider.overrideWithValue(_Stock(DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1')), shop)),
      servicesProvider.overrideWith((ref) async => [
        for (final i in shop.goods)
          ServiceItem(id: i.id, workspaceId: 'ws-1', name: i.name, priceCents: i.priceCents, active: true, stockable: true, sellable: i.sellable),
      ]),
      tillPortProvider.overrideWithValue(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)),
      tillDrawerPortProvider.overrideWithValue(drawer),
      tillSessionsEnabledProvider.overrideWithValue(true),
      tillLayoutPortProvider.overrideWithValue(store),
      tillLayoutsOnProvider.overrideWithValue(true),
      tillPassKeysProvider.overrideWith((ref, workspaceId) => const []),
    ],
  );
  await _settle(tester);
}

/// Lets the reads, the sheets and the till's own queue run.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps [key] and waits for what it opens.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// A page with [cells] at every size.
TillPage _page(String name, [List<TillCell> cells = const []]) =>
    TillPage(name: name, grids: {for (final s in TillLayoutSize.classes) s: TillGrid(cols: 4, rows: 4, cells: cells)});

/// Whether the line of [id] is ticked.
bool _ticked(WidgetTester tester, String id) =>
    tester.widget<Checkbox>(find.descendant(of: find.byKey(ValueKey('choose-items-$id')), matching: find.byType(Checkbox))).value!;

void main() {
  for (final size in _sizes) {
    final at = '${size.width.toInt()}';

    testWidgets('$at: an empty till has Choose items; a tick puts the item on sale and its key stands there', (tester) async {
      final shop = _Shop([_item('beer', 'Beer'), _item('coffee', 'Coffee'), _item('leaflet', 'Leaflet', price: 0), _item('shirt', 'Shirt', sizes: true)]);
      await _open(tester, shop, size: size, newItem: (_, _, {required workspaceId}) async => null);
      expect(find.text('Nothing to sell yet'), findsOneWidget);
      expect(find.byKey(const ValueKey('till-new-item')), findsOneWidget);
      final button = tester.getRect(find.byKey(_choose));
      final notice = tester.getRect(find.byKey(const ValueKey('till-nothing-to-sell')));
      if (size.width < 600) {
        expect(button.width, greaterThan(size.width * .9), reason: 'as wide as the page');
      } else {
        expect(button.width, lessThan(size.width / 3));
        final other = tester.getRect(find.byKey(const ValueKey('till-new-item')));
        expect(button.expandToInclude(other).center.dx, moreOrLessEquals(notice.center.dx, epsilon: 1), reason: 'in the middle');
      }

      await _tap(tester, 'till-choose-items');
      expect(_ticked(tester, 'beer'), isFalse);
      expect(find.text('Not on sale'), findsNWidgets(2));
      expect(find.textContaining('Sizes and colours: sold with an invoice'), findsOneWidget);
      expect(find.byKey(const ValueKey('choose-items-leaflet')), findsNothing, reason: 'it has no price to go on sale with');
      await _tap(tester, 'choose-items-beer');
      expect(_ticked(tester, 'beer'), isTrue);
      await _tap(tester, 'choose-items-save');
      expect(shop.saves.single.$1, [(itemId: 'beer', revision: 1, sellable: true)], reason: 'the changed item only');
      expect(find.byKey(_save), findsNothing);
      expect(find.byKey(const ValueKey('till-key-beer')), findsOneWidget);
      expect(find.byKey(const ValueKey('till-key-coffee')), findsNothing);
      expect(find.byKey(const ValueKey('till-nothing-to-sell')), findsNothing);
    });

    testWidgets('$at: from an empty category the list says where a ticked item stands; the basket stays', (tester) async {
      final shop = _Shop([_item('beer', 'Beer', sold: true), _item('soup', 'Soup')]);
      await _open(tester, shop, size: size, pages: [
        _page('Drinks', [TillCell(kindWire: TillWidgetKind.itemKey.wire, col: 0, row: 0, params: tillItemKeyParams('beer', 'Beer'))]),
        _page('Plats'),
      ]);
      await _tap(tester, 'till-layout-key-0');
      await _tap(tester, 'till-layout-tab-1');
      expect(find.text('No item in Plats yet'), findsOneWidget);
      if (size.width > 600) {
        final area = tester.getRect(find.byType(TillRoute));
        expect(tester.getCenter(find.byKey(_choose)).dy, inInclusiveRange(area.height * .25, area.height * .8), reason: 'in the place of the grid');
      }
      await _tap(tester, 'till-choose-items');
      expect(find.textContaining('also not under “Plats”, is under “All items”'), findsOneWidget);
      expect(find.byKey(const ValueKey('choose-items-layout')), findsOneWidget);
      expect(_ticked(tester, 'beer'), isTrue);
      await _tap(tester, 'choose-items-soup');
      await _tap(tester, 'choose-items-save');
      await _tap(tester, 'till-layout-tab-all');
      expect(find.byKey(const ValueKey('till-key-soup')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('till-basket')), matching: find.textContaining('Beer')), findsWidgets);
    });

    testWidgets('$at: who may sell but not change items reads whom to ask', (tester) async {
      await _open(tester, _Shop([_item('beer', 'Beer')]), size: size, manages: false);
      expect(find.text('Nothing to sell yet'), findsOneWidget);
      expect(find.text('Ask somebody who manages the items.'), findsOneWidget);
      expect(find.byKey(_choose), findsNothing);
      expect(find.byKey(const ValueKey('till-new-item')), findsNothing);
    });

    testWidgets('$at: the readiness counts what the till sells, and an item chosen there makes it ready', (tester) async {
      await _open(tester, _Shop([_item('beer', 'Beer'), _item('shirt', 'Shirt', sizes: true, sold: true)]), size: size);
      await _tap(tester, 'till-readiness');
      final sheet = find.byKey(const ValueKey('counter-readiness-sheet'));
      expect(find.descendant(of: sheet, matching: find.text('No item can be sold yet')), findsOneWidget);
      expect(find.byKey(const ValueKey('counter-readiness-summary-ready')), findsNothing);
      await tester.tap(find.descendant(of: sheet, matching: find.byKey(_choose)));
      await _settle(tester);
      await _tap(tester, 'choose-items-beer');
      await _tap(tester, 'choose-items-save');
      expect(find.byKey(const ValueKey('counter-readiness-summary-ready')), findsOneWidget);
      expect(find.text('1 item can be sold'), findsOneWidget);
    });
  }

  testWidgets('an item that changed meanwhile: nothing is saved, the ticks stay, and the next save goes with what is read now', (tester) async {
    final shop = _Shop([_item('beer', 'Beer'), _item('coffee', 'Coffee')]);
    await _open(tester, shop);
    await _tap(tester, 'till-choose-items');
    await _tap(tester, 'choose-items-beer');
    shop
      ..goods = [_item('beer', 'Beer', revision: 4), _item('coffee', 'Coffee')]
      ..fails = const StockConfigStale();
    await _tap(tester, 'choose-items-save');
    expect(find.textContaining('An item was changed in the meantime, so nothing was saved.'), findsOneWidget);
    expect(_ticked(tester, 'beer'), isTrue);
    await _tap(tester, 'choose-items-save');
    expect(shop.saves.last.$1, [(itemId: 'beer', revision: 4, sellable: true)]);
    expect(find.byKey(const ValueKey('till-key-beer')), findsOneWidget);
  });

  testWidgets('an answer that was lost: the same changes go again under the same request', (tester) async {
    final shop = _Shop([_item('beer', 'Beer')])..fails = Exception('no connection');
    await _open(tester, shop);
    await _tap(tester, 'till-choose-items');
    await _tap(tester, 'choose-items-beer');
    await _tap(tester, 'choose-items-save');
    expect(find.byKey(_save), findsOneWidget, reason: 'the list stays open with what was ticked');
    await _tap(tester, 'choose-items-save');
    expect(shop.saves, hasLength(2));
    expect(shop.saves.first.$2, shop.saves.last.$2);
    expect(find.byKey(const ValueKey('till-key-beer')), findsOneWidget);
  });

  testWidgets('a long list can be searched, and a save without a change sends nothing', (tester) async {
    expect(saleChanges([_item('a', 'A', sold: true), _item('b', 'B', sold: true)], const {'a': true, 'b': false}), [(itemId: 'b', revision: 1, sellable: false)]);
    final shop = _Shop([for (var i = 0; i < 12; i++) _item('i$i', 'Item $i')]);
    await _open(tester, shop);
    await _tap(tester, 'till-choose-items');
    await tester.enterText(find.byKey(const ValueKey('choose-items-search')), 'item 11');
    await _settle(tester);
    expect(find.byKey(const ValueKey('choose-items-i11')), findsOneWidget);
    expect(find.byKey(const ValueKey('choose-items-i1')), findsNothing);
    await _tap(tester, 'choose-items-save');
    expect(shop.saves, isEmpty);
    expect(find.byKey(_save), findsNothing);
  });

  testWidgets('New item opens the form and comes back to the till with the item there', (tester) async {
    final shop = _Shop([]);
    await _open(tester, shop, newItem: (context, ref, {required workspaceId}) async {
      shop.goods = [_item('tea', 'Tea', sold: true)];
      ref.invalidate(stockItemsProvider(workspaceId));
      return 'tea';
    });
    await _tap(tester, 'till-new-item');
    expect(find.byKey(const ValueKey('till-key-tea')), findsOneWidget);
  });

  testWidgets('a list that cannot be read opens nothing and says so', (tester) async {
    bool? saved;
    await pumpApp(
      tester,
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) =>
              TextButton(onPressed: () async => saved = await ChooseItems.open(context, ref, workspaceId: 'ws-1'), child: const Text('open')),
        ),
      ),
      overrides: [...standardTestOverrides(), itemsOnSaleProvider.overrideWithValue(_Unread())],
    );
    await tester.tap(find.text('open'));
    await _settle(tester);
    expect(saved, isFalse);
    expect(find.byKey(_save), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('on a phone with large words both buttons of an empty category are in sight, and the payment under them', (tester) async {
    await _open(tester, _Shop([_item('beer', 'Beer', sold: true)]), text: 1.6, pages: [
      _page('Drinks', [TillCell(kindWire: TillWidgetKind.itemKey.wire, col: 0, row: 0, params: tillItemKeyParams('beer', 'Beer'))]),
      _page('Food'),
    ]);
    await _tap(tester, 'till-layout-tab-1');
    for (final key in ['till-choose-items', 'till-page-all-items', 'till-pay']) {
      expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget, reason: key);
    }
  });

  testWidgets('a till that is resized keeps what it says and its buttons, with nothing in the basket', (tester) async {
    await _open(tester, _Shop([_item('beer', 'Beer', sold: true), _item('soup', 'Soup')]), pages: [
      _page('Drinks', [TillCell(kindWire: TillWidgetKind.itemKey.wire, col: 0, row: 0, params: tillItemKeyParams('beer', 'Beer'))]),
      _page('Plats'),
    ]);
    await _tap(tester, 'till-layout-tab-1');
    for (final size in [_sizes[1], _sizes[2], _sizes[0]]) {
      tester.view.physicalSize = size;
      await _settle(tester);
      expect(find.text('No item in Plats yet'), findsOneWidget, reason: 'at ${size.width}');
      expect(find.byKey(_choose).hitTestable(), findsOneWidget);
      expect(tester.getSize(find.byKey(_choose)).width, size.width < 600 ? greaterThan(size.width * .9) : lessThan(size.width / 3));
    }
    await _tap(tester, 'till-choose-items');
    expect(find.byKey(_save), findsOneWidget);
  });
}
