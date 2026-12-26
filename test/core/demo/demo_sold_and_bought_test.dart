// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers as the server does: "I sell this" and "I buy this", saved with an item, decide what the lines of an
// invoice, of an order to a supplier and of a bill are offered.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/item_offer.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

void main() {
  testWidgets('what is only bought is offered to a purchase and to no sale, what is only sold the other way round', (tester) async {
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

    final cloths = await commands.createItem(
      demoFirstSpaceId,
      const NewStockItemDraft(name: 'Cleaning cloths', priceCents: null, inventoryUnit: 'piece', sellable: false),
      'r-cloths',
    );
    final jam = await commands.createItem(
      demoFirstSpaceId,
      const NewStockItemDraft(name: 'Own jam', priceCents: 450, inventoryUnit: 'piece', purchasable: false),
      'r-jam',
    );
    final goods = await container.read(invoiceGoodsCatalogueProvider).items(demoFirstSpaceId);
    final sold = {for (final g in ItemOffer.toSell(goods)) g.id};
    expect((sold.contains(cloths.id), sold.contains(jam.id)), (false, true));
    expect(goods.map((g) => g.id), contains(cloths.id), reason: 'it is read, for the lines that have it');

    final items = await container.refresh(servicesProvider.future);
    final bought = {for (final i in ItemOffer.toBuy(items)) i.id};
    expect((bought.contains(cloths.id), bought.contains(jam.id)), (true, false));
  });
}
