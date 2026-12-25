// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ways from an item to its opening stock: an item that never moved offers them in the list (a chip on the phone,
// the toolbar at the desk) and on its own page, each opens the page at that item; an item that moved offers none, and
// who lacks one of the two rights gets none and causes no question to the server.
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/features/stock/presentation/stock_item_page.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart';
import 'stock_items_fakes.dart';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

/// Who may enter the opening stock.
const _opener = {
  WorkspacePermission.viewStock,
  WorkspacePermission.manageStock,
  WorkspacePermission.approveStockAdjustments,
};

/// The items list of a business whose Wine has moved and whose Tea has not.
Future<FakeNeverMoved> _open(
  WidgetTester tester,
  Size size, {
  Set<WorkspacePermission> held = _opener,
}) async {
  final operations = FakeNeverMoved({'i-Tea'});
  await pumpApp(
    tester,
    null,
    router: stockItemsRouter(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(FakeItemQueries()),
      stockConfigCommandsProvider.overrideWithValue(FakeItemConfig()),
      stockRegistryProvider.overrideWithValue(FakeItemRegistry()),
      stockCodeResolverProvider.overrideWithValue(FakeItemResolver()),
      stockTagsStoreProvider.overrideWithValue(DemoStockTags()),
      stockOperationsProvider.overrideWithValue(operations),
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement}),
    ],
  );
  await settleStock(tester);
  return operations;
}

/// The way to the opening stock of [item], wherever it stands on the screen.
Finder _way(String item) => find.byKey(ValueKey('stock-item-opening-$item'));

void main() {
  testWidgets('on a phone the card of an item that never moved opens its opening stock', (tester) async {
    await _open(tester, _phone);
    expect(_way('i-Wine'), findsNothing);
    expect(find.descendant(of: _way('i-Tea'), matching: find.text('Opening stock')), findsOneWidget);
    await tester.ensureVisible(_way('i-Tea'));
    await tester.tap(_way('i-Tea'));
    await settleStock(tester);
    expect(find.text('opened /stock/opening?item=i-Tea'), findsOneWidget);
  });

  testWidgets('at the desk the toolbar offers it for the item that never moved, not for the other', (tester) async {
    await _open(tester, _desk);
    await tickStockItem(tester, 'i-Wine');
    expect(_way('i-Wine'), findsNothing);
    await tickStockItem(tester, 'i-Wine');
    await tickStockItem(tester, 'i-Tea');
    await tester.tap(_way('i-Tea'));
    await settleStock(tester);
    expect(find.text('opened /stock/opening?item=i-Tea'), findsOneWidget);
  });

  for (final (name, size) in [('a phone', _phone), ('a desk', _desk)]) {
    testWidgets('on $name the page of an item offers it as long as the item has not moved', (tester) async {
      await _open(tester, size);
      await openStockItem(tester, 'i-Tea');
      expect(itemAction('stock-item-opening-i-Tea'), findsOneWidget);
      await tapItemAction(tester, 'stock-item-opening-i-Tea');
      expect(find.text('opened /stock/opening?item=i-Tea'), findsOneWidget);

      await _open(tester, size);
      await openStockItem(tester, 'i-Wine');
      expect(find.byType(StockItemPage), findsOneWidget);
      expect(itemAction('stock-item-opening-i-Wine'), findsNothing);
    });
  }

  testWidgets('who lacks one of the two rights is offered nothing, and the server is not asked', (tester) async {
    for (final right in [WorkspacePermission.manageStock, WorkspacePermission.approveStockAdjustments]) {
      final operations = await _open(tester, _phone, held: _opener.difference({right}));
      expect(find.byKey(const ValueKey('stock-item-open-i-Tea')), findsOneWidget);
      expect(_way('i-Tea'), findsNothing, reason: 'without ${right.name}');
      expect(operations.asked, 0, reason: 'without ${right.name}');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
