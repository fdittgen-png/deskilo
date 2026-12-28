// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till offers what the business sells: each item kept in stock with a price has its key, with or without a till
// category, and a published layout that leads to no item never hides them.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/domain/till_reach.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _till = DrawerTill(id: 'till-1', name: 'Front', active: true);
const _ids = ['beer', 'coffee', 'magnesium'];

/// The three items of a new business: beer and coffee in a category of the till, magnesium in none.
const _goods = [
  StockItem(id: 'beer', name: 'Beer', unit: 'piece', tillCategory: 'drinks'),
  StockItem(id: 'coffee', name: 'Coffee', unit: 'piece', tillCategory: 'drinks'),
  StockItem(id: 'magnesium', name: 'Magnesium', unit: 'piece'),
];

/// The stock of a business that keeps [goods].
class _Stock extends DemoStockQueries {
  // ignore: use_super_parameters, the super parameter is private and cannot be named here
  _Stock(DemoStockLedger ledger, this.goods) : super(ledger);

  final List<StockItem> goods;

  @override
  Future<List<StockItem>> items(String workspaceId) async => goods;
}

/// The catalogue row of [id], at 3.50.
ServiceItem _service(String id, {bool sellable = true}) =>
    ServiceItem(id: id, workspaceId: 'ws-1', name: id, priceCents: 350, active: true, stockable: true, sellable: sellable);

/// A key that opens page [page].
TillCell _opens(int page, String label, {int col = 0}) =>
    TillCell(kindWire: TillWidgetKind.categoryKey.wire, col: col, row: 0, params: tillCategoryKeyParams(page, label));

/// A key that sells [id].
TillCell _sells(String id, {int col = 0}) =>
    TillCell(kindWire: TillWidgetKind.itemKey.wire, col: col, row: 0, params: tillItemKeyParams(id, id));

/// A page with the same [cells] at every size.
TillPage _page(String name, [List<TillCell> cells = const []]) => TillPage(
  name: name,
  grids: {for (final s in TillLayoutSize.classes) s: TillGrid(cols: 4, rows: 4, cells: cells)},
);

/// The till of a business with [goods], over the published [pages].
Future<void> _open(
  WidgetTester tester, {
  required List<TillPage> pages,
  List<StockItem> goods = _goods,
  List<ServiceItem>? services,
  Size size = const Size(390, 844),
}) async {
  final store = DemoTillLayouts(items: {..._ids});
  final v = await store.save('ws-1', requestId: 'r1', tillId: _till.id, layout: TillLayout(name: 'Front', pages: pages), expectedVersion: 0);
  await store.publish('ws-1', requestId: 'r2', tillId: _till.id, expectedVersion: v);
  final drawer = DemoTillDrawer(tills: [_till]);
  await drawer.openSession('ws-1', requestId: 'o', tillId: _till.id, floatMinor: 0);
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(_Stock(DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1')), goods)),
      servicesProvider.overrideWith((ref) async => services ?? [for (final id in _ids) _service(id)]),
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

/// Lets the reads and the till's own queue run.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    final at = '${size.width.toInt()} px';

    testWidgets('$at: under a layout of empty categories, each priced item has its key', (tester) async {
      await _open(tester, size: size, pages: [
        _page('Start', [_opens(1, 'Boissons'), _opens(2, 'Plats', col: 1)]),
        _page('Boissons'),
        _page('Plats'),
      ]);
      for (final id in _ids) {
        expect(find.byKey(ValueKey('till-key-$id')), findsOneWidget, reason: id);
      }
    });

    testWidgets('$at: one item put into a category: its key opens a page with it', (tester) async {
      await _open(tester, size: size, pages: [
        _page('Start', [_opens(1, 'Boissons'), _opens(2, 'Plats', col: 1)]),
        _page('Boissons', [_sells('beer')]),
        _page('Plats'),
      ]);
      expect(find.byKey(const ValueKey('till-layout-laid-out')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('till-layout-key-0')));
      await _settle(tester);
      expect(find.descendant(of: find.byKey(const ValueKey('till-layout-key-0')), matching: find.text('Beer')), findsOneWidget);
    });
  }

  /// A page with [cells] at its own size only, as a layout chosen per size is.
  TillPage perSize(String name, Map<TillLayoutSize, List<TillCell>> cells) =>
      TillPage(name: name, grids: {for (final e in cells.entries) e.key: TillGrid(cols: 4, rows: 4, cells: e.value)});

  /// Drinks: beer and coffee on the phone, beer on the tablet, nothing on the desk.
  List<TillPage> drinks() => [
    perSize('Boissons', {
      TillLayoutSize.phone: [_sells('beer'), _sells('coffee', col: 1)],
      TillLayoutSize.tablet: [_sells('beer')],
      TillLayoutSize.desk: const [],
    }),
    _page('Plats', [_sells('magnesium')]),
  ];
  final empty = find.byKey(const ValueKey('till-page-empty'));

  testWidgets('a page laid out per size: what a size leaves out is under All items, and an empty page says so', (tester) async {
    for (final (size, keys, isEmpty, more) in const [
      (Size(390, 844), 2, false, false),
      (Size(1280, 800), 1, false, true),
      (Size(1440, 900), 0, true, true),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, size: size, pages: drinks());
      final on = [for (var i = 0; i < 3; i++) if (find.byKey(ValueKey('till-layout-key-$i')).evaluate().isNotEmpty) i];
      expect(on.length, keys, reason: '$size');
      expect(empty.evaluate().isNotEmpty, isEmpty, reason: '$size');
      expect(find.byKey(const ValueKey('till-layout-tab-all')).evaluate().isNotEmpty, more, reason: '$size');
    }
    expect(find.text('Boissons has no item at this screen size'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('till-page-all-items')));
    await _settle(tester);
    for (final id in _ids) {
      expect(find.byKey(ValueKey('till-key-$id')), findsOneWidget, reason: id);
    }
    await tester.tap(find.byKey(const ValueKey('till-layout-tab-0')));
    await _settle(tester);
    expect(empty, findsOneWidget);
  });

  testWidgets('a window resized keeps the page and the lines of the basket', (tester) async {
    await _open(tester, pages: drinks().reversed.toList());
    await tester.tap(find.byKey(const ValueKey('till-layout-tab-1')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('till-layout-key-1')));
    await _settle(tester);
    tester.view.physicalSize = const Size(1440, 900) * tester.view.devicePixelRatio;
    await _settle(tester);
    expect(empty, findsOneWidget, reason: 'still on Boissons');
    expect(find.descendant(of: find.byKey(const ValueKey('till-basket')), matching: find.textContaining('Coffee')), findsWidgets);
    tester.view.physicalSize = const Size(390, 844) * tester.view.devicePixelRatio;
    await _settle(tester);
    expect(find.byKey(const ValueKey('till-layout-key-1')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('till-basket')), matching: find.textContaining('Coffee')), findsWidgets);
  });

  testWidgets('an item off sale has no key; one with sizes says so and never reaches the basket', (tester) async {
    await _open(tester, pages: [_page('Start')], goods: const [
      StockItem(id: 'beer', name: 'Beer', unit: 'piece', sellable: false),
      StockItem(id: 'coffee', name: 'Coffee', unit: 'piece', hasVariants: true),
      StockItem(id: 'magnesium', name: 'Magnesium', unit: 'piece'),
    ]);
    expect(find.byKey(const ValueKey('till-key-beer')), findsNothing);
    expect(find.byKey(const ValueKey('till-key-variants-coffee')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('till-key-coffee')));
    await _settle(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('till-basket')), matching: find.textContaining('Coffee')), findsNothing);
    expect(find.text('Sizes and colours are sold with an invoice'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('till-key-magnesium')));
    await _settle(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('till-basket')), matching: find.textContaining('Magnesium')), findsWidgets);
  });

  test('what can be rung up: every page once, also in a loop; a free item too, not one with sizes', () {
    const keys = [
      TillKey(id: 'beer', name: 'Beer', unit: 'piece', grossMinor: 350),
      TillKey(id: 'coffee', name: 'Coffee', unit: 'piece', grossMinor: 0),
      TillKey(id: 'magnesium', name: 'Magnesium', unit: 'piece', grossMinor: 350, hasVariants: true),
    ];
    Set<String> reached(List<TillPage> pages) => tillReachableItems(TillLayout(name: 'F', pages: pages), keys, width: 390, height: 844);
    expect(reached([_page('A', [_opens(1, 'B')]), _page('B', [_opens(0, 'A'), _sells('beer', col: 1), _sells('gone', col: 2)])]), {'beer'});
    expect(reached([_page('A', [_sells('coffee'), _sells('magnesium', col: 1)])]), {'coffee'});
    expect(reached([_page('A', [_sells('magnesium')])]), isEmpty);
  });

  testWidgets('a layout with only a free item stands, and its key sells it', (tester) async {
    await _open(
      tester,
      pages: [_page('Hot', [_sells('coffee')])],
      goods: const [StockItem(id: 'coffee', name: 'Coffee', unit: 'piece')],
      services: [const ServiceItem(id: 'coffee', workspaceId: 'ws-1', name: 'Coffee', priceCents: 0, active: true, stockable: true)],
    );
    expect(find.byKey(const ValueKey('till-layout-laid-out')), findsOneWidget);
    expect(find.text('Free of charge'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('till-layout-key-0')));
    await _settle(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('till-basket')), matching: find.textContaining('Coffee')), findsWidgets);
  });
}
