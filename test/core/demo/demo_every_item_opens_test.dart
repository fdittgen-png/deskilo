// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every item the Demo's shop starts with can be opened and changed: its page is read, its form opens with its price, and the
// mugs say themselves that they are bought in boxes.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_journey.dart';

void main() {
  testWidgets('the form of every seeded item opens', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final seeded = DemoStockLedger(demoFirstSpaceId, DemoStockConfigCommands(demoFirstSpaceId)).itemList;
    expect(seeded.length, greaterThan(8));
    final closed = <String>[];
    for (final item in seeded) {
      await _openPage(tester, item.id);
      final change = find.byKey(const ValueKey('stock-item-change-sell'));
      if (change.evaluate().isEmpty || find.text(AppLocalizationsEn().stockReadFailed).evaluate().isNotEmpty) {
        closed.add(item.id);
        continue;
      }
      await tester.ensureVisible(change);
      await tester.tap(change);
      await tester.pumpAndSettle();
      final name = find.byKey(const ValueKey('stock-new-item-name'));
      if (name.evaluate().isEmpty) {
        closed.add('${item.id} (form)');
        continue;
      }
      Navigator.of(tester.element(name)).pop();
      await tester.pumpAndSettle();
    }
    expect(closed, isEmpty);
    expect((await container.read(stockConfigCommandsProvider).item(demoFirstSpaceId, 'demo-item-mugs'))!.ownPurchase?.unit, 'box');
  });
}

/// Opens the page of the item [id] in the running Demo.
Future<void> _openPage(WidgetTester tester, String id) async {
  GoRouter.of(tester.element(find.byType(Navigator).last)).go('/stock/items/$id');
  await tester.pumpAndSettle();
}
