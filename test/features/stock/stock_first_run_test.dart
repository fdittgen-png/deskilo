// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4350: what the Stock page says when nothing is in stock yet, at a phone and a desk width. A business that has
// just switched the goods ledger on has no place and no item: the page says where to start, with "Add your
// first place" and "Add your first item" for whoever manages the stock (and no button for whoever does not);
// with a place and an item it says that nothing is in stock, and offers to enter what lies on the shelves (the
// opening stock for who may enter it, else a count) and to order from a supplier, each only with its right and its
// feature; a read that failed never invites. The tab of the movements says what will stand there. "Add an item" chooses among the services
// that are not kept in stock yet; with none, it says to add a service first and offers to open the services.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/features/stock/application/stock_view.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/presentation/stock_items_screen.dart';
import 'package:deskilo/features/stock/presentation/stock_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart';
import 'stock_items_fakes.dart';

final _en = AppLocalizationsEn();

class _Stock implements StockQueries {
  _Stock({this.kept = const [], this.unstockedItems = const [], this.placesKnown = true, this.itemsFail = false});

  final List<StockItem> kept;
  final List<StockItem> unstockedItems;
  final bool placesKnown;

  /// The read of the items fails.
  final bool itemsFail;

  @override
  Future<StockPage<StockOnHandRow>> onHandPage(String workspaceId, {String? itemId, String? locationId, int limit = 50, StockCursor? after}) async =>
      const StockPage(rows: [], complete: true);

  @override
  Future<List<StockItem>> items(String workspaceId) async => itemsFail ? throw StateError('offline') : kept;

  @override
  Future<StockPage<StockMovementRow>> movementsPage(String workspaceId, {String? itemId, String? locationId, int limit = 50, StockCursor? after}) async =>
      const StockPage(rows: [], complete: true);

  @override
  Future<List<StockItem>> unstocked(String workspaceId) async => unstockedItems;

  @override
  Future<List<StockPlace>> places(String workspaceId) async => placesKnown ? const [StockPlace(id: 'p', code: 'MAIN', name: 'Main')] : const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Registry implements StockRegistry {
  @override
  Future<StockPage<StockRegistryRow>> page(String workspaceId, {String? placeId, bool noHome = false, int limit = 50, StockCursor? after}) async =>
      const StockPage(rows: [], complete: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(WidgetTester tester, Widget home, _Stock stock, Size size, {Set<WorkspacePermission>? held, bool noPlaces = false}) async {
  // #4480 -- the items list opens its items at their addresses: it is pumped under the app's item routes.
  final items = home is StockItemsScreen;
  await pumpApp(
    tester,
    items ? null : home,
    router: items ? stockItemsRouter(list: home) : null,
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(stock),
      stockRegistryProvider.overrideWithValue(_Registry()),
      if (noPlaces) stockPlaceConfigsProvider.overrideWith((ref, id) async => const <StockPlaceConfig>[]) else stockConfigCommandsProvider.overrideWithValue(DemoStockConfigCommands('ws-1')),
      myPermissionsProvider.overrideWithValue(held ?? {WorkspacePermission.viewStock, WorkspacePermission.manageStock}),
    ],
  );
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The rights and features of someone who may enter goods and order them.
const _all = {WorkspacePermission.viewStock, WorkspacePermission.manageStock, WorkspacePermission.managePurchases};

/// The same person, who may also enter the opening stock.
const _opener = {..._all, WorkspacePermission.approveStockAdjustments};
const _features = {
  WorkspaceFeature.stockManagement,
  WorkspaceFeature.stockCounts,
  WorkspaceFeature.purchases,
  WorkspaceFeature.purchaseOrders,
};

/// The stock page of a business with a place and an item and nothing in stock, with the pages its buttons open.
Future<void> _openEmpty(
  WidgetTester tester,
  Size size, {
  Set<WorkspacePermission> held = _all,
  Set<WorkspaceFeature> features = _features,
  StockTab tab = StockTab.onHand,
  bool itemsFail = false,
  double textScale = 1,
  Set<String>? neverMoved = const {'i'},
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  Widget page(GoRouterState state) => Scaffold(body: Text('opened ${state.uri}'));
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      initialLocation: '/stock',
      routes: [
        GoRoute(
          path: '/stock',
          builder: (_, _) => StockScreen(tab: tab),
          routes: [
            for (final under in const ['counts', 'opening']) GoRoute(path: under, builder: (_, state) => page(state)),
          ],
        ),
        GoRoute(path: '/money/purchase-orders/new', builder: (_, state) => page(state)),
      ],
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(_Stock(kept: const [StockItem(id: 'i', name: 'Beans', unit: 'kg')], itemsFail: itemsFail)),
      stockConfigCommandsProvider.overrideWithValue(DemoStockConfigCommands('ws-1')),
      stockOperationsProvider.overrideWithValue(FakeNeverMoved(neverMoved)),
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue(features),
    ],
  );
  await settleStock(tester);
}

final _enter = find.byKey(const ValueKey('stock-empty-count'));
final _opening = find.byKey(const ValueKey('stock-empty-opening'));
final _order = find.byKey(const ValueKey('stock-empty-order'));

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('a business with no place and no item is told where to start', (tester) async {
        await _open(tester, const StockScreen(), _Stock(placesKnown: false), size, noPlaces: true);
        expect(find.byKey(const ValueKey('stock-first-run')), findsOneWidget);
        expect(find.text(_en.stockFirstRunPlace), findsOneWidget);
        expect(find.text(_en.stockFirstRunItem), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-empty')), findsNothing);
      });

      testWidgets('someone who may not manage the stock is told, with no button that would be refused', (tester) async {
        await _open(tester, const StockScreen(), _Stock(placesKnown: false), size, noPlaces: true, held: {WorkspacePermission.viewStock});
        expect(find.byKey(const ValueKey('stock-first-run')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-first-place')), findsNothing);
        expect(find.byKey(const ValueKey('stock-first-item')), findsNothing);
      });

      testWidgets('with an item the page asks only for the first place', (tester) async {
        await _open(tester, const StockScreen(), _Stock(kept: const [StockItem(id: 'i', name: 'Beans', unit: 'kg')], placesKnown: false), size, noPlaces: true);
        expect(find.byKey(const ValueKey('stock-first-place')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-first-item')), findsNothing);
      });

      testWidgets('with a place and an item it offers to enter what is there, and to order', (tester) async {
        await _openEmpty(tester, size);
        expect(find.byKey(const ValueKey('stock-first-run')), findsNothing);
        expect(find.text('Nothing is in stock yet.'), findsOneWidget);
        expect(find.descendant(of: _enter, matching: find.text('Enter what is on your shelves')), findsOneWidget);
        expect(find.descendant(of: _order, matching: find.text('New purchase order')), findsOneWidget);
        for (final button in [_enter, _order]) {
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        }

        await tester.tap(_enter);
        await settleStock(tester);
        expect(find.text('opened /stock/counts?add=1'), findsOneWidget);
      });

      testWidgets('who may enter the opening stock gets the page with all items, also without the counts', (tester) async {
        for (final features in [_features, _features.difference({WorkspaceFeature.stockCounts})]) {
          await _openEmpty(tester, size, held: _opener, features: features);
          expect(_enter, findsNothing);
          expect(find.descendant(of: _opening, matching: find.text('Enter what is on your shelves')), findsOneWidget);
          expect(tester.getSize(_opening).height, greaterThanOrEqualTo(48));
          await tester.tap(_opening);
          await settleStock(tester);
          expect(find.text('opened /stock/opening'), findsOneWidget);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });

      testWidgets('the count stays where the opening stock cannot be entered', (tester) async {
        for (final (held, still, why) in [
          (_all, {'i'}, 'without the right to approve adjustments'),
          (_opener, <String>{}, 'with no item left that never moved'),
          (_opener, null, 'at a server that does not know the question'),
        ]) {
          await _openEmpty(tester, size, held: held, neverMoved: still);
          expect(_opening, findsNothing, reason: why);
          expect(_enter, findsOneWidget, reason: why);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });

      testWidgets('the new purchase order opens at its address', (tester) async {
        await _openEmpty(tester, size);
        await tester.tap(_order);
        await settleStock(tester);
        expect(find.text('opened /money/purchase-orders/new'), findsOneWidget);
      });

      testWidgets('each button is there only with its right and its feature', (tester) async {
        for (final (held, features, enter, order) in [
          ({WorkspacePermission.viewStock}, _features, false, false),
          ({WorkspacePermission.viewStock, WorkspacePermission.managePurchases}, _features, false, true),
          ({WorkspacePermission.manageStock}, _features, true, false),
          (_all, _features.difference({WorkspaceFeature.stockCounts}), false, true),
          (_all, _features.difference({WorkspaceFeature.purchaseOrders}), true, false),
          (_all, _features.difference({WorkspaceFeature.purchases}), true, false),
        ]) {
          await _openEmpty(tester, size, held: held, features: features);
          expect(find.text(_en.stockEmpty), findsOneWidget);
          expect(_enter, enter ? findsOneWidget : findsNothing, reason: '$held $features');
          expect(_order, order ? findsOneWidget : findsNothing, reason: '$held $features');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });

      testWidgets('a read that failed never invites', (tester) async {
        await _openEmpty(tester, size, itemsFail: true);
        expect(find.byKey(const ValueKey('stock-first-run')), findsNothing);
        expect(_enter, findsNothing);
        expect(_order, findsNothing);
      });

      testWidgets('the tab of the movements says what will stand there', (tester) async {
        await _openEmpty(tester, size, tab: StockTab.movements);
        expect(find.text('Every delivery, transfer, sale and correction of your goods will stand here.'), findsOneWidget);
        expect(_enter, findsNothing);
      });

      testWidgets('"Add an item" with no service to choose from says to add a service first', (tester) async {
        await _open(tester, const StockItemsScreen(), _Stock(), size);
        await tester.tap(find.byKey(const ValueKey('stock-item-add')));
        await tester.pump();
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byKey(const ValueKey('stock-item-add-none')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-item-add-services')), findsOneWidget);
      });

      testWidgets('"Add an item" lists the services that are not kept in stock yet', (tester) async {
        await _open(tester, const StockItemsScreen(), _Stock(unstockedItems: const [StockItem(id: 's1', name: 'Latte', unit: 'piece')]), size);
        await tester.tap(find.byKey(const ValueKey('stock-item-add')));
        await tester.pump();
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byKey(const ValueKey('stock-item-candidate-s1')), findsOneWidget);
        expect(find.text('Latte'), findsOneWidget);
      });
    });
  }
}
