// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the stock settings of an item show and do not let anybody change: the tracking once stock has moved, with since
// when, and "I sell this" while the item is not sold, with the way to where its price is asked for.
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/presentation/stock_items_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart';
import 'stock_items_fakes.dart';

final _en = AppLocalizationsEn();

/// The stock settings with the wine as [wine] has it.
class _Wine extends FakeItemConfig {
  _Wine(this.wine);

  final StockItemConfig wine;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => wine;
}

/// Opens the stock settings of [wine] on a phone, with lots and expiry asked for.
Future<void> _open(WidgetTester tester, StockItemConfig wine) async {
  await pumpApp(
    tester,
    null,
    router: stockItemsRouter(list: const StockItemsScreen()),
    size: const Size(390, 844),
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(FakeItemQueries()),
      stockConfigCommandsProvider.overrideWithValue(_Wine(wine)),
      stockRegistryProvider.overrideWithValue(FakeItemRegistry()),
      stockCodeResolverProvider.overrideWithValue(FakeItemResolver()),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewStock, WorkspacePermission.manageStock}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement, WorkspaceFeature.stockLots}),
    ],
  );
  await settleStock(tester);
  await openStockItem(tester, 'i-Wine');
  await tapItemAction(tester, 'stock-edit-item-i-Wine');
}

void main() {
  testWidgets('once stock has moved the tracking is shown, cannot be changed, and says since when', (tester) async {
    await _open(tester, FakeItemConfig.wine.withMovedSince(DateTime.utc(2026, 12, 3, 9)));
    final tracking = find.byKey(const ValueKey('stock-item-tracking'));
    await tester.ensureVisible(tracking);
    expect(tester.widget<SegmentedButton<String>>(tracking).onSelectionChanged, isNull);
    expect(find.text(_en.stockItemTrackingStays('Dec 3, 2026')), findsOneWidget);
  });

  testWidgets('before the first movement the tracking can be chosen', (tester) async {
    await _open(tester, FakeItemConfig.wine);
    final tracking = find.byKey(const ValueKey('stock-item-tracking'));
    expect(tester.widget<SegmentedButton<String>>(tracking).onSelectionChanged, isNotNull);
  });

  testWidgets('an item that is not sold is put on sale in its details, and the switch here says so', (tester) async {
    await _open(
      tester,
      const StockItemConfig(
        itemId: 'i-Wine', revision: 4, stockable: true, purchasable: true, sellable: false, inventoryUnit: 'l', tracking: 'none',
        shelfLifeDays: null, units: [], codes: [],
      ),
    );
    final sold = find.byKey(const ValueKey('stock-item-sellable'));
    expect(tester.widget<SwitchListTile>(sold).onChanged, isNull);
    expect(find.descendant(of: sold, matching: find.text(_en.stockItemSellInDetails)), findsOneWidget);
  });
}
