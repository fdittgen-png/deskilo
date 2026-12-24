// SPDX-License-Identifier: AGPL-3.0-or-later
// #4479 -- the supplier article sheet: an article without a unit of its own follows the unit its item's group buys it in, and says so; one
// with a unit of its own says that too; and the way back to the group is the first choice of the picker.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/presentation/stock_mapping_editor.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _follows = "This article follows its item's group: when the group changes its purchase unit, the article changes with it.";
const _own = 'This article has a unit of its own.';

/// The item groups as the server answers them: every item buys in cartons, by its group.
class _Groups implements ItemGroups {
  @override
  Future<ItemEffective> effective(String workspaceId, String itemId) async => ItemEffective(
    itemId: itemId,
    groupId: 'g-1',
    params: const {groupParamPurchaseUnit: EffectiveParam(value: 'carton', source: 'group', group: 'Drinks')},
    problems: const [],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    testWidgets('on a $name an article follows its group\'s unit until it has its own, and goes back', (tester) async {
      final config = DemoStockConfigCommands('ws-1');
      await pumpApp(
        tester,
        Builder(
          builder: (context) => TextButton(
            key: const ValueKey('open'),
            onPressed: () => showStockMappings(context, workspaceId: 'ws-1', itemId: 'demo-item-mugs', itemName: 'Mugs'),
            child: const Text('open'),
          ),
        ),
        size: size,
        overrides: [
          stockConfigCommandsProvider.overrideWithValue(config),
          itemGroupsProvider.overrideWithValue(_Groups()),
          enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.stockManagement, WorkspaceFeature.stockItemGroups}),
        ],
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('stock-mapping-demo-map-1')));
      await _settle(tester);
      expect(find.textContaining(_own), findsOneWidget, reason: 'the demo article is bought in boxes of its own');
      await tester.ensureVisible(find.byKey(const ValueKey('stock-mapping-unit')));
      await tester.tap(find.byKey(const ValueKey('stock-mapping-unit')));
      await _settle(tester);
      await tester.tap(find.text('From the item\'s group: carton').last);
      await _settle(tester);
      expect(find.text(_follows), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('stock-mapping-save')));
      await tester.tap(find.byKey(const ValueKey('stock-mapping-save')));
      await _settle(tester);
      expect((await config.mappings('ws-1')).singleWhere((m) => m.id == 'demo-map-1').purchaseUnit, isNull, reason: 'back to the group: no unit of its own');
      expect(tester.takeException(), isNull);
    });
  }
}
