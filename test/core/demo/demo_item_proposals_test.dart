// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a group proposes for a new item, the whole way through the Demo's screens: the price from what one costs, and the point
// at which it is ordered again at one site. After the save the item's page and the list of what to order say the same.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/stock/stock_item_uses_app.dart' show usesChoose, usesKey, usesTap;
import '../../helpers/demo_journey.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;

final _en = AppLocalizationsEn();

/// What stands in the field [key].
String _text(WidgetTester tester, String key) => tester.widget<EditableText>(find.descendant(of: usesKey(key), matching: find.byType(EditableText))).controller.text;

/// Types [text] into the field [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(usesKey(key));
  await tester.enterText(usesKey(key), text);
  await settleStock(tester);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('at $width px a new drink takes its price and its reorder point from its group, and is on the list of what to order', (tester) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final journey = DemoJourney.start();
      addTearDown(journey.dispose);
      journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
      await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      final router = container.read(routerProvider)..go('/stock/items');
      await settleStock(tester);
      await usesTap(tester, 'stock-item-add');
      await usesTap(tester, 'stock-item-new');

      await _type(tester, 'stock-new-item-name', 'Ginger beer');
      await usesChoose(tester, 'stock-item-form-group', 'Drinks');
      expect(_text(tester, 'stock-new-item-price'), isEmpty, reason: 'nobody said yet what one costs');
      await _type(tester, 'stock-item-cost', '2.00');
      // 2.00 and 35 % on it are 2.70, with 20 % VAT 3.24, and the group rounds up to 0.05
      expect(_text(tester, 'stock-new-item-price'), '3.25');
      expect(usesKey('stock-item-price-from'), findsOneWidget);

      // this business has more than one site: it says for which of them the point is
      await usesTap(tester, 'stock-item-form-reorder-site-0');
      await tester.tap(find.textContaining(RegExp(r'^MAIN\b')).last);
      await settleStock(tester);
      final places = await container.read(stockConfigCommandsProvider).places(demoFirstSpaceId);
      final site = places.singleWhere((p) => p.code == 'MAIN' && p.parentId == null).id;
      expect(_text(tester, 'stock-item-form-reorder-point-$site'), '12');
      expect(_text(tester, 'stock-item-form-reorder-quantity-$site'), '24');
      expect(tester.widget<Text>(usesKey('stock-item-form-reorder-point-from')).data, _en.itemGroupFrom('Drinks'));
      await usesTap(tester, 'stock-new-item-save');
      expect(usesKey('stock-new-item-save'), findsNothing, reason: 'all of it is saved, so the form closes');

      final item = (await container.read(stockQueriesProvider).items(demoFirstSpaceId)).singleWhere((i) => i.name == 'Ginger beer');
      expect((await container.read(stockServiceCreatorProvider)!.facts(item.id))!.priceCents, 325);

      router.go('/stock/items/${item.id}');
      await tester.pumpAndSettle();
      final sells = find.descendant(of: usesKey('stock-item-section-use-sell'), matching: find.textContaining('3.25'));
      expect(sells, findsOneWidget);
      final keeps = find.descendant(of: usesKey('stock-item-section-use-keep'), matching: find.textContaining('12 '));
      expect(keeps, findsOneWidget);

      router.go('/stock/reorder');
      await tester.pumpAndSettle();
      expect(find.textContaining('Ginger beer'), findsWidgets, reason: 'none is on hand, so it is below its point');
      final toOrder = await container.read(stockReorderProvider).replenishment(demoFirstSpaceId);
      expect(toOrder.noSupplier.singleWhere((g) => g.itemId == item.id).quantity.text, '24');
    });
  }
}
