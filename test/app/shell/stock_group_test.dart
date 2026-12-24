// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4299 -- the Stock group of the navigation, opened as a person does, on a
// phone and on a desk: Items, Places and Stock settings (and the balances and
// the movement log) are reached from the one group below Purchases, and each
// lands on its own page. One entry, "Stock", opens the balances and the
// movement log, which are two tabs of one page; it and the items are there
// with the group's daily pages; the places and the stock settings wait under
// Setup. The movement log keeps its own address and its own search result.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_classes.dart' show placeOf;
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart';
import 'package:deskilo/features/stock/application/stock_view.dart';
import 'package:deskilo/features/stock/presentation/stock_items_screen.dart';
import 'package:deskilo/features/stock/presentation/stock_places_screen.dart';
import 'package:deskilo/features/stock/presentation/stock_screen.dart';
import 'package:deskilo/features/stock/presentation/stock_settings_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';

Future<void> _open(WidgetTester tester, Size size, {Set<WorkspacePermission>? held}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: const {'stockManagement': true, 'purchases': true, 'supplyExpenses': true},
  );
  workspace.myMember = workspace.myMember.copyWith(isOwner: true, isAdmin: true);
  final stockConfig = DemoStockConfigCommands('ws-1');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        webShellProvider.overrideWithValue(true),
        stockQueriesProvider.overrideWithValue(DemoStockQueries(DemoStockLedger('ws-1', stockConfig))),
        stockConfigCommandsProvider.overrideWithValue(stockConfig),
        // like every member they may book a place, so the app opens on the plan, where the menu is
        if (held != null) myPermissionsProvider.overrideWithValue({WorkspacePermission.makeReservations, ...held}),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Brings the Stock group's entries into view: the drawer on a phone, the
/// sidebar on a desk.
Future<void> _showGroup(WidgetTester tester, {required bool phone}) async {
  if (phone) {
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
  }
  final scrollable = find.descendant(
    of: find.byKey(const ValueKey('shell-drawer')),
    matching: find.byType(Scrollable),
  );
  final group = _group('stock');
  if (scrollable.evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(group, 80, scrollable: scrollable.first);
  }
  await openMenuGroup(tester, 'stock');
  // What a person sees at once: the daily pages, not yet the setup.
  expect(find.byKey(const ValueKey('drawer-stock-items')), findsOneWidget);
  expect(find.byKey(const ValueKey('drawer-stock-settings')), findsNothing);
  await openMenuGroupWhole(tester, 'stock');
  await tester.pumpAndSettle();
}

/// A drawer group by its id: its tile is keyed `drawer-group-<id>-<open>`.
Finder _group(String id) => find.byWidgetPredicate(
  (w) =>
      w is ExpansionTile &&
      w.key is PageStorageKey &&
      const ['true', 'false'].any((open) => (w.key! as PageStorageKey).value == 'drawer-group-$id-$open'),
);

Future<void> _openEntry(WidgetTester tester, String key, Type screen, {required bool phone}) async {
  await _showGroup(tester, phone: phone);
  final entry = find.byKey(ValueKey(key));
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
  expect(find.byType(screen), findsOneWidget, reason: key);
}

/// The tab the stock page shows, as its own control says it.
StockTab _shownTab(WidgetTester tester) =>
    tester.widget<SegmentedButton<StockTab>>(find.byKey(const ValueKey('stock-tabs'))).selected.single;

/// Opens the search with its keys and types [words].
Future<void> _search(WidgetTester tester, String words) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('search-field')), words);
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
}

void main() {
  const manager = {
    WorkspacePermission.viewStock,
    WorkspacePermission.manageStock,
    WorkspacePermission.manageConfiguration,
    WorkspacePermission.workspaceSettings,
    WorkspacePermission.managePurchases,
    WorkspacePermission.viewFinances,
  };
  for (final (name, size, phone) in [
    ('phone', const Size(390, 844), true),
    ('desk', const Size(1440, 900), false),
  ]) {
    testWidgets('on a $name the Stock group is below Purchases and holds every stock page', (tester) async {
      await _open(tester, size, held: manager);
      await _showGroup(tester, phone: phone);

      for (final (key, level) in [
        ('drawer-stock', 'stock'),
        ('drawer-stock-items', 'stock'),
        ('drawer-stock-places', 'stock-setup'),
        ('drawer-stock-settings', 'stock-setup'),
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
        expect(menuPlaceOf(tester, key), level, reason: key);
      }
      expect(find.byKey(const ValueKey('drawer-stock-movements')), findsNothing, reason: 'the movements are a tab of Stock');
      final purchases = tester.getTopLeft(_group('purchases')).dy;
      final stock = tester.getTopLeft(_group('stock')).dy;
      expect(stock, greaterThan(purchases), reason: 'Stock is below Purchases');
    });

    testWidgets('on a $name who may only look reaches both tabs from the one entry', (tester) async {
      await _open(tester, size, held: const {WorkspacePermission.viewStock});
      await _openEntry(tester, 'drawer-stock', StockScreen, phone: phone);
      expect(_shownTab(tester), StockTab.onHand);

      await tester.tap(find.descendant(of: find.byKey(const ValueKey('stock-tabs')), matching: find.text('Movements')));
      await tester.pumpAndSettle();
      expect(_shownTab(tester), StockTab.movements);
    });

    testWidgets('on a $name the address of the movements opens their tab', (tester) async {
      await _open(tester, size, held: const {WorkspacePermission.viewStock});
      ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go('/stock/movements');
      await tester.pumpAndSettle();
      expect(_shownTab(tester), StockTab.movements);
    });

    for (final (key, screen) in [
      ('drawer-stock-items', StockItemsScreen),
      ('drawer-stock-places', StockPlacesScreen),
      ('drawer-stock-settings', StockSettingsScreen),
    ]) {
      testWidgets('on a $name $key opens its own page', (tester) async {
        await _open(tester, size, held: manager);
        await _openEntry(tester, key, screen, phone: phone);
      });
    }
  }

  test('both tabs and a movement stand on the entry Stock', () {
    for (final path in ['/stock', '/stock/movements', '/stock/movements/m-1']) {
      expect(placeOf(path), 'drawer-stock', reason: path);
    }
  });

  testWidgets('the search still finds the movements by their name', (tester) async {
    await _open(tester, const Size(1440, 900), held: const {WorkspacePermission.viewStock});
    await _search(tester, 'Movements');
    await tester.tap(find.byKey(const ValueKey('search-result-page:drawer-stock-movements')));
    await tester.pumpAndSettle();
    expect(_shownTab(tester), StockTab.movements);
  });

  testWidgets('the search offers no movements to who may not read the stock', (tester) async {
    await _open(tester, const Size(1440, 900), held: const {WorkspacePermission.managePurchases});
    await _search(tester, 'Movements');
    expect(find.byKey(const ValueKey('search-result-page:drawer-stock-movements')), findsNothing);
  });

  testWidgets('a person who may only look finds the pages but not the settings', (tester) async {
    await _open(tester, const Size(390, 844), held: const {WorkspacePermission.viewStock});
    await _showGroup(tester, phone: true);

    expect(find.byKey(const ValueKey('drawer-stock-items')), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-stock-places')), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-stock-settings')), findsNothing);
  });
}
