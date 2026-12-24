// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the list of items offers beside its rows. The filter "Without a home place" stands only while the business
// keeps goods in more than one place, as the hint in the row does; a filter that is gone narrows nothing.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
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
        expect(_noHome, findsNothing);
        expect(find.byKey(const ValueKey('stock-registry-all')), findsNothing, reason: 'one choice is no choice');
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
}
