// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo sets an item up as the server does: a shirt in sizes and a drink in packs of six, each from one save, and each
// on sale at its price only at the end.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_journey.dart';

void main() {
  testWidgets('one save makes the shirt with its sizes and the drink with its pack of 6', (tester) async {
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
    final groups = container.read(itemGroupsProvider);
    final services = container.read(stockServiceCreatorProvider)!;
    StockItemSave form() => StockItemSave(services: services, commands: commands, groups: groups, registry: container.read(stockRegistryProvider), workspaceId: demoFirstSpaceId);
    final size = (await commands.dimensions(demoFirstSpaceId)).firstWhere((d) => d.active && d.values.length > 1);

    final shirt = form();
    await shirt.save(StockItemValues(
      name: 'Club shirt', priceCents: 1900, vatRateId: null, unit: 'piece', barcode: '2000000000017',
      more: StockItemMore(variants: [for (final v in size.values.take(2)) StockVariant(id: null, values: {size.id: v.id!}, priceCents: null, active: true, label: '')]),
    ));
    expect(shirt.saved.last, StockItemPart.onSale);
    expect(await commands.variants(demoFirstSpaceId, shirt.itemId!), hasLength(2));
    expect((await commands.item(demoFirstSpaceId, shirt.itemId!))!.sellable, isTrue);
    expect((await services.facts(shirt.itemId!))!.priceCents, 1900);

    final drink = form();
    await drink.save(const StockItemValues(
      name: 'Lemonade', priceCents: 250, vatRateId: null, unit: 'piece',
      more: StockItemMore(groupId: 'demo-group-drinks', tracking: 'lot', shelfLifeDays: 90, units: [StockUnitDraft(unit: 'box', factorNum: 6, factorDen: 1)]),
    ));
    final stored = (await commands.item(demoFirstSpaceId, drink.itemId!))!;
    expect((stored.sellable, stored.units.single.factorNum), (true, 6));
    expect((await services.facts(drink.itemId!))!.priceCents, 250);

    // the group writes how the goods are told apart; a value of the item's own stays until it is given back
    final juice = StockItemSave(services: services, commands: commands, groups: groups, registry: container.read(stockRegistryProvider), workspaceId: demoFirstSpaceId);
    StockItemValues juiceOf(StockItemMore more) => StockItemValues(name: 'Juice', priceCents: 300, vatRateId: null, unit: 'piece', more: more);
    Future<(String, int?, bool)> juiceNow() async {
      final held = (await commands.item(demoFirstSpaceId, juice.itemId!))!;
      return (held.tracking, held.shelfLifeDays, (await groups.effective(demoFirstSpaceId, juice.itemId!)).params['tracking']!.own);
    }

    await juice.save(juiceOf(const StockItemMore(groupId: 'demo-group-drinks', tracking: 'lot', shelfLifeDays: 180)));
    expect(await juiceNow(), ('lot', 180, false));
    await juice.save(juiceOf(const StockItemMore(groupId: 'demo-group-drinks', tracking: 'expiry', shelfLifeDays: 180)));
    expect(await juiceNow(), ('expiry', 180, true));
    await juice.save(juiceOf(const StockItemMore(groupId: 'demo-group-drinks', inherited: {'tracking'}, tracking: 'lot', shelfLifeDays: 180)));
    expect(await juiceNow(), ('lot', 180, false));

    // the pages of the shirt and of the drink show every use, and where a value comes from
    await _openPage(tester, shirt.itemId!);
    for (final use in ['sell', 'buy', 'keep', 'lots', 'packs']) {
      expect(find.byKey(ValueKey('stock-item-section-use-$use')), findsOneWidget, reason: use);
      expect(find.byKey(ValueKey('stock-item-change-$use')), findsOneWidget, reason: use);
    }
    expect(_in('stock-item-section-use-lots', _en.itemGroupNo), findsOneWidget, reason: 'a shirt has no batches');
    expect(_in('stock-item-section-use-packs', _en.labelWithValue(_en.stockEditCode, '2000000000017')), findsOneWidget);
    expect(find.text(_en.stockItemUseVariantCount(2)), findsOneWidget);
    expect(find.byKey(const ValueKey('stock-item-change-variants')), findsOneWidget);
    expect(find.byKey(const ValueKey('stock-item-change-components')), findsOneWidget);

    await _openPage(tester, drink.itemId!);
    expect(find.byKey(const ValueKey('stock-item-pack-box')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('stock-item-from-tracking'))).data, _en.itemGroupFrom('Drinks'));
    expect(tester.widget<Text>(find.byKey(const ValueKey('stock-item-from-shelf_life_days'))).data, _en.itemGroupOwn);
  });
}

final _en = AppLocalizationsEn();

/// The [text] in the card with the key [card].
Finder _in(String card, String text) => find.descendant(of: find.byKey(ValueKey(card)), matching: find.text(text));

/// Opens the page of the item [id] in the running Demo.
Future<void> _openPage(WidgetTester tester, String id) async {
  GoRouter.of(tester.element(find.byType(Navigator).last)).go('/stock/items/$id');
  await tester.pumpAndSettle();
}
