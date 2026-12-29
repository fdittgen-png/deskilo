// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the list of items offers beside its rows. The filter "Without a home place" stands only while the business
// keeps goods in more than one place, as the hint in the row does; a filter that is gone narrows nothing. The menu of a
// row at the desk opens by its button, a right click and the keyboard, and holds each action only with its right and
// its feature.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart';
import 'stock_items_fakes.dart';

final _en = AppLocalizationsEn();

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

const _manager = {WorkspacePermission.viewStock, WorkspacePermission.manageStock, WorkspacePermission.manageServices};
const _features = {WorkspaceFeature.stockManagement, WorkspaceFeature.stockItemGroups, WorkspaceFeature.stockTags};

/// The places the business has, changed while the list stands (a place closed on another page).
class _Places extends Notifier<int> {
  @override
  int build() => 2;

  /// Keeps the first [count] places.
  void keep(int count) => state = count;
}

final _count = NotifierProvider<_Places, int>(_Places.new);

/// A real place of the business, the [index]th.
StockPlaceConfig _place(int index) => StockPlaceConfig(
  id: 'p-$index',
  revision: 1,
  kind: 'warehouse',
  code: 'P$index',
  name: 'Place $index',
  barcode: null,
  parentId: null,
  active: true,
  virtual: false,
);

/// The place the goods of suppliers come from: no place of the business, so it never counts as a second one.
const _supplier = StockPlaceConfig(
  id: 'p-SUP',
  revision: 1,
  kind: 'virtual',
  code: 'SUP',
  name: '',
  barcode: null,
  parentId: null,
  active: true,
  virtual: true,
);

/// The list of items of a business with [places] places of its own; null: the places cannot be read.
Future<FakeItemRegistry> _open(
  WidgetTester tester,
  Size size, {
  int? places = 2,
  Set<WorkspacePermission> held = _manager,
  Set<WorkspaceFeature> features = _features,
}) async {
  final money = DemoMoney()
    ..services.addAll(const [
      ServiceItem(id: 'i-Wine', workspaceId: 'ws-1', name: 'Wine', priceCents: 1250, active: true),
      ServiceItem(id: 'i-Tea', workspaceId: 'ws-1', name: 'Tea', priceCents: 300, active: true),
    ]);
  final registry = FakeItemRegistry(money: money);
  await pumpApp(
    tester,
    null,
    router: stockItemsRouter(),
    size: size,
    overrides: [
      ...standardTestOverrides(money: money),
      stockQueriesProvider.overrideWithValue(FakeItemQueries()),
      stockConfigCommandsProvider.overrideWithValue(FakeItemConfig()),
      stockPlaceConfigsProvider.overrideWith((ref, id) async {
        if (places == null) throw StateError('offline');
        return [for (var i = 0; i < ref.watch(_count); i++) _place(i), _supplier];
      }),
      stockRegistryProvider.overrideWithValue(registry),
      stockTagsStoreProvider.overrideWithValue(DemoStockTags()),
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue(features),
      if (places != null && places != 2) _count.overrideWithBuild((ref, _) => places),
    ],
  );
  await settleStock(tester);
  return registry;
}

final _noHome = find.byKey(const ValueKey('stock-registry-no-home'));

final _wine = find.byKey(const ValueKey('stock-item-i-Wine'));

/// The row's own button of its menu.
final _more = find.descendant(of: _wine, matching: find.byKey(const ValueKey('records-action-more')));

/// The actions the open menu holds, in its order.
List<String> _offered(WidgetTester tester) => [
  for (final w in tester.widgetList<PopupMenuItem<Object?>>(find.byWidgetPredicate((w) => w is PopupMenuItem)))
    if (w.key case ValueKey<String>(:final value)) value.replaceFirst('records-action-', ''),
];

void main() {
  for (final (name, size) in [('phone', _phone), ('desk', _desk)]) {
    group('the filter "Without a home place" on a $name', () {
      testWidgets('stands beside the places of a business that has two', (tester) async {
        await _open(tester, size);
        expect(_noHome, findsOneWidget);
        expect(find.text('Without a home place'), findsOneWidget);
      });

      testWidgets('is gone with one place, and when the places could not be read', (tester) async {
        await _open(tester, size, places: 1);
        expect(find.byKey(const ValueKey('stock-item-i-Wine')), findsOneWidget, reason: 'the items are listed');
        expect(find.byKey(const ValueKey('stock-registry-no-home')), findsNothing);
        expect(find.byKey(const ValueKey('stock-registry-free')), findsOneWidget, reason: 'the other filter stays');
        expect(find.byKey(const ValueKey('stock-registry-search')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await _open(tester, size, places: null);
        expect(_noHome, findsNothing);
      });

      testWidgets('chosen and then gone, it narrows the list no longer', (tester) async {
        final registry = await _open(tester, size);
        await tester.tap(_noHome);
        await settleStock(tester);
        expect(registry.filters.last, (place: null, noHome: true));
        expect(find.byKey(const ValueKey('stock-item-i-Wine')), findsNothing);

        ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('stock-registry-search')))).read(_count.notifier).keep(1);
        await settleStock(tester);
        expect(_noHome, findsNothing);
        expect(registry.filters.last, (place: null, noHome: false));
        expect(find.byKey(const ValueKey('stock-item-i-Wine')), findsOneWidget);
        expect(find.text(_en.stockEmptyFiltered), findsNothing);
      });
    });
  }

  group('the menu of a row', () {
    const all = ['details', 'home', 'group', 'tags', 'variants', 'suppliers'];

    testWidgets('opens by its button, a right click and the keyboard, with the same actions', (tester) async {
      await _open(tester, _desk);
      for (final (way, ask) in <(String, Future<void> Function())>[
        ('button', () => tester.tap(_more)),
        ('right click', () => tester.tap(find.byKey(const ValueKey('stock-item-name-i-Wine')), buttons: kSecondaryMouseButton)),
        (
          'keyboard',
          () async {
            Focus.of(tester.element(find.byKey(const ValueKey('stock-items-grid-rows')))).requestFocus();
            await tester.pump();
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
            await tester.pump();
            await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
          },
        ),
      ]) {
        await ask();
        await settleStock(tester);
        expect(_offered(tester), all, reason: way);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settleStock(tester);
        expect(_offered(tester), isEmpty, reason: 'Escape closes it');
      }
    });

    testWidgets('runs the action on its row and opens no item', (tester) async {
      await _open(tester, _desk);
      // Tea has no home place yet
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('stock-item-i-Tea')), matching: find.byKey(const ValueKey('records-action-more'))));
      await settleStock(tester);
      await tester.tap(find.byKey(const ValueKey('records-action-home')));
      await settleStock(tester);
      expect(find.byKey(const ValueKey('stock-item-form-at-keep')), findsOneWidget, reason: 'the form, at the home place');
      expect(find.descendant(of: find.byKey(const ValueKey('stock-new-item-name')), matching: find.text('Tea')), findsOneWidget, reason: 'of the row');
      expect(find.byKey(const ValueKey('stock-item-panel-i-Tea')), findsNothing);
    });

    testWidgets('holds each action only with its right and its feature', (tester) async {
      for (final (held, features, offered) in [
        ({WorkspacePermission.viewStock, WorkspacePermission.manageStock}, _features, all),
        ({WorkspacePermission.viewStock, WorkspacePermission.manageServices}, _features, ['details']),
        (_manager, {WorkspaceFeature.stockManagement}, ['details', 'home', 'variants', 'suppliers']),
      ]) {
        await _open(tester, _desk, held: held, features: features);
        await tester.tap(_more);
        await settleStock(tester);
        expect(_offered(tester), offered, reason: '$held $features');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('is not there for who may only look', (tester) async {
      await _open(tester, _desk, held: const {WorkspacePermission.viewStock});
      expect(_more, findsNothing);
      await tester.tap(find.byKey(const ValueKey('stock-item-name-i-Wine')), buttons: kSecondaryMouseButton);
      await settleStock(tester);
      expect(_offered(tester), isEmpty);
    });
  });
}
