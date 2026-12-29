// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The gift set of the Demo's reference business, through the real app: its page names the mugs and the beans it is packed
// from and says how many can still be packed; the owner puts one mug in it instead of two, and the page counts anew.
import 'dart:math';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/stock/providers/stock_item_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/stock/item_composition_app.dart' show compositionCard, onCard, saveComposition, typeInto;
import '../../helpers/demo_journey.dart';
import '../../helpers/screens/stock_items_app.dart';

final _en = AppLocalizationsEn();

/// How much of [item] lies in the business's own places, as the page of the stock on hand has it.
Future<double> _held(ProviderContainer container, String item) async {
  final places = await container.read(stockConfigCommandsProvider).places(demoFirstSpaceId);
  final own = {for (final p in places) if (!p.virtual) p.id};
  final rows = (await container.read(stockQueriesProvider).onHandPage(demoFirstSpaceId, itemId: item, limit: 200)).rows;
  return [for (final r in rows) if (own.contains(r.locationId)) double.parse(r.quantity.text)].fold<double>(0, (a, b) => a + b);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('at $width px the owner reads what the gift set is packed from, and changes it', (tester) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final journey = DemoJourney.start();
      addTearDown(journey.dispose);
      journey.root
          .read(pendingDemoLinkProvider.notifier)
          .hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
      await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      final on = container.read(enabledFeaturesSyncProvider);
      expect(on, containsAll([WorkspaceFeature.stockRecipes, ...requirementChain(WorkspaceFeature.stockRecipes)]));

      container.read(routerProvider).go('/stock/items/${DemoStockLedger.coffeeSetId}');
      await settleStock(tester);
      await tester.ensureVisible(compositionCard);
      expect(onCard('Mugs'), findsOneWidget);
      // other items that never moved can still get an opening stock; the set, packed from others, has none of its own
      final offered = await container.read(stockOpeningOfferProvider(demoFirstSpaceId).future);
      expect(offered, isNotEmpty);
      expect(offered, isNot(contains(DemoStockLedger.coffeeSetId)));
      expect(find.text(_en.stockMoveReasonOpening), findsNothing);
      expect(onCard('Coffee beans'), findsOneWidget);
      expect(onCard(_en.itemCompositionWasteOnTop('0.25 kg', '2%')), findsOneWidget);
      final mugs = await _held(container, 'demo-item-mugs');
      final beans = await _held(container, 'demo-item-beans');
      // a set takes a quarter of a kilo of beans and two percent on top of it
      String enough({required int mugsEach}) => _en.itemCompositionEnough('${min(mugs ~/ mugsEach, beans ~/ 0.255)}');
      expect(onCard(enough(mugsEach: 2)), findsOneWidget);

      expect(enough(mugsEach: 1), isNot(enough(mugsEach: 2)), reason: 'the mugs decide, not the beans');

      await tapItemAction(tester, 'stock-item-change-components');
      await typeInto(tester, 'parts[0].quantity', '1');
      await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
      await settleStock(tester);
      expect(onCard(enough(mugsEach: 1)), findsOneWidget);
    });
  }
}
