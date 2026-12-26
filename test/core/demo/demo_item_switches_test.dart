// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's shop shows both ends of an item's switches: cleaning cloths, which it only buys, and postcards, which it hands
// out for nothing. The list says "Not sold" and "Free of charge", an order to a supplier offers both, a document of sale
// offers the postcards only, and their few pieces lie in the depot, where nothing else of the Demo lies.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_stock_ids.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/item_offer.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

final _en = AppLocalizationsEn();

Finder _key(String key) => find.byKey(ValueKey(key));

/// Frames enough for a page to arrive (bounded: a page that keeps a spinner never settles).
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the shop that keeps stock at [at], as its owner, in a wide window.
Future<ProviderContainer> _open(WidgetTester tester, String at) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  container.read(routerProvider).go(at);
  await _frames(tester);
  return container;
}

/// Every text of the row of the item [id].
String _row(WidgetTester tester, String id) => tester
    .widgetList<Text>(find.descendant(of: _key('stock-item-$id'), matching: find.byType(Text)))
    .map((t) => t.data ?? '')
    .join(' ');

void main() {
  testWidgets('the list says which item is not sold and which is free of charge, and the filter finds the free one', (tester) async {
    final container = await _open(tester, Routes.stockItems);
    expect(_row(tester, 'demo-item-cloths'), contains(_en.itemPriceNotSold));
    expect(_row(tester, 'demo-item-postcards'), contains(_en.itemPriceFree));
    container.read(routerProvider).go(Routes.stockItemsFree);
    await _frames(tester);
    expect(_key('stock-item-demo-item-postcards'), findsOneWidget);
    expect(_key('stock-item-demo-item-cloths'), findsNothing, reason: 'an item that is not sold has no price');
    expect(_key('stock-item-demo-item-mugs'), findsNothing);
  });

  testWidgets('a purchase offers both, a sale the free one only, and neither is still to become an item', (tester) async {
    final container = await _open(tester, '/stock');
    final bought = ItemOffer.toBuy(await container.read(servicesProvider.future)).map((s) => s.id);
    expect(bought, containsAll(['demo-item-cloths', 'demo-item-postcards']));
    final sold = ItemOffer.toSell(await container.read(invoiceGoodsCatalogueProvider).items(demoFirstSpaceId)).map((g) => g.id);
    expect(sold, contains('demo-item-postcards'));
    expect(sold, isNot(contains('demo-item-cloths')));
    final candidates = await container.read(stockQueriesProvider).unstocked(demoFirstSpaceId);
    expect(candidates.where((c) => c.id.startsWith('demo-item-')), isEmpty, reason: 'what the shop keeps from the start is an item already');
  });

  testWidgets('their few pieces lie in the depot and nowhere else', (tester) async {
    final container = await _open(tester, '/stock');
    final rows = (await container.read(stockQueriesProvider).onHandPage(demoFirstSpaceId)).rows;
    for (final (id, pieces) in [('demo-item-cloths', '24'), ('demo-item-postcards', '150')]) {
      final row = rows.singleWhere((r) => r.itemId == id);
      expect((row.locationId, row.quantity.text), (DemoStockPlace.depotBack, pieces), reason: id);
    }
    expect(rows.where((r) => r.locationId == DemoStockPlace.depotBack), hasLength(2), reason: 'nothing else lies there');
  });
}
