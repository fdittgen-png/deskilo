// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo shows the example in the form of its goods as a business of its own would see it: a drink bought in boxes of six,
// and a shirt in sizes, which comes by the piece. Nothing is saved by looking.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_item_example.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_journey.dart';

void main() {
  testWidgets('the drink in boxes and the shirt show what buying and selling them does', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final commands = container.read(stockConfigCommandsProvider);
    StockItemSave form() => StockItemSave(
      services: container.read(stockServiceCreatorProvider)!,
      commands: commands,
      groups: container.read(itemGroupsProvider),
      registry: container.read(stockRegistryProvider),
      workspaceId: demoFirstSpaceId,
    );
    final size = (await commands.dimensions(demoFirstSpaceId)).firstWhere((d) => d.active && d.values.length > 1);
    final shirt = form();
    await shirt.save(StockItemValues(
      name: 'Club shirt', priceCents: 1900, vatRateId: null, unit: 'piece',
      more: StockItemMore(variants: [for (final v in size.values.take(2)) StockVariant(id: null, values: {size.id: v.id!}, priceCents: null, active: true, label: '')]),
    ));
    final drink = form();
    await drink.save(const StockItemValues(
      name: 'Lemonade', priceCents: 250, vatRateId: null, unit: 'piece', purchaseUnit: 'box',
      more: StockItemMore(
        groupId: 'demo-group-drinks',
        tracking: 'lot',
        shelfLifeDays: 90,
        units: [StockUnitDraft(unit: 'box', factorNum: 6, factorDen: 1, priceCents: 1400)],
      ),
    ));

    final lemonade = await _exampleOf(tester, drink.itemId!);
    expect(lemonade, hasLength(3));
    expect(lemonade[0], allOf(contains('2'), contains('Box of 6'), contains('12')));
    expect(lemonade[1], allOf(contains('11'), contains('2.50')));
    expect(lemonade[2], allOf(contains('5'), contains('14.00')));

    final before = (await commands.item(demoFirstSpaceId, shirt.itemId!))!.revision;
    final said = await _exampleOf(tester, shirt.itemId!);
    expect(said[0], contains('10'));
    expect(said[1], allOf(contains('9'), contains('19.00')));
    expect((await commands.item(demoFirstSpaceId, shirt.itemId!))!.revision, before, reason: 'nothing is saved by looking');
  });
}

/// The sentences of the example in the form of the item [id], opened from its page in the running Demo and closed again.
Future<List<String>> _exampleOf(WidgetTester tester, String id) async {
  final router = GoRouter.of(tester.element(find.byType(Navigator).last))..go('/stock/items/$id');
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('stock-item-change-sell')));
  await tester.tap(find.byKey(const ValueKey('stock-item-change-sell')));
  await tester.pumpAndSettle();
  await tester.pump(StockItemExample.pause);
  await tester.pumpAndSettle();
  final said = [
    for (var i = 0; find.byKey(ValueKey('stock-item-example-$i')).evaluate().isNotEmpty; i++)
      tester.widget<Text>(find.byKey(ValueKey('stock-item-example-$i'))).data!,
  ];
  router.pop();
  await tester.pumpAndSettle();
  return said;
}
