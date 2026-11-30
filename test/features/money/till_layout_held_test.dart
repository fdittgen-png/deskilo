// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 (part B) -- a layout change never reaches an open sale. The till shows the layout it met first; a layout published while a sale
// is open changes nothing on screen; once the basket is empty again, "Load the new layout" is offered, and the till shows the new layout
// only when the person at the till takes it. The rule itself is pure (tillLayoutShown).
import 'package:deskilo/core/demo/data/demo_receipt_printer.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/core/demo/demo_receipt_printer_overrides.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/domain/till_layout_hold.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_keys.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_printer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _till = 'till-1';
const _milk = TillKey(id: 'demo-item-milk', name: 'Oat milk', unit: 'l');

/// A layout named [name] whose first key sells the milk; [second] adds a Next customer key beside it (the layout told apart on screen).
TillLayout _layout(String name, {bool second = false}) {
  final grid = TillGrid(cols: 4, rows: 5, cells: [
    TillCell(kindWire: TillWidgetKind.itemKey.wire, col: 0, row: 0, params: tillItemKeyParams('demo-item-milk', 'Oat milk')),
    if (second) TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 1, row: 0, params: const {tillCellFunctionParam: 'next_customer'}),
  ]);
  return TillLayout(name: name, pages: [TillPage(name: 'Sale', grids: {for (final s in TillLayoutSize.values) s: grid})]);
}

/// Saves and publishes [layout] for [_till] over the store's current version.
Future<void> _publish(DemoTillLayouts store, TillLayout layout, int expected) async {
  final v = await store.save('ws-1', requestId: 'save-$expected', tillId: _till, layout: layout, expectedVersion: expected);
  await store.publish('ws-1', requestId: 'publish-$expected', tillId: _till, expectedVersion: v);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('the rule', () {
    final one = _layout('Front');
    final two = TillLayout(name: 'Front', version: 2, pages: one.pages);

    test('the first layout met is shown as it is', () {
      expect(tillLayoutShown(const TillLayoutHold(), one, saleOpen: true), (layout: one, offerNew: false));
    });

    test('a newer layout is offered only while no sale is open, and never shown before it is taken', () {
      final held = TillLayoutHold(taken: true, layout: one);
      expect(tillLayoutShown(held, two, saleOpen: true), (layout: one, offerNew: false));
      expect(tillLayoutShown(held, two, saleOpen: false), (layout: one, offerNew: true));
      expect(tillLayoutShown(TillLayoutHold(taken: true, layout: two), two, saleOpen: false), (layout: two, offerNew: false));
    });

    test('a layout taken off the till is offered the same way: the generated keys come back when taken', () {
      final held = TillLayoutHold(taken: true, layout: one);
      expect(tillLayoutShown(held, null, saleOpen: false), (layout: one, offerNew: true));
      expect(tillLayoutShown(const TillLayoutHold(taken: true), null, saleOpen: false), (layout: null, offerNew: false));
    });
  });

  testWidgets('a layout published during a sale reaches the till only when it is loaded, after the sale', (tester) async {
    final store = DemoTillLayouts(items: {'demo-item-milk'});
    await _publish(store, _layout('Front'), 0);
    final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
    final session = TillSession(port: till, workspaceId: 'ws-1');
    await pumpApp(
      tester,
      Scaffold(
        body: TillKeysOrLayout(
          workspaceId: 'ws-1',
          tillId: _till,
          items: const AsyncValue.data([_milk]),
          session: session,
          onTap: (_, _) {},
          onPayCash: () {},
        ),
      ),
      overrides: [
        ...standardTestOverrides(),
        tillLayoutPortProvider.overrideWithValue(store),
        tillLayoutsOnProvider.overrideWithValue(true),
        tillPortProvider.overrideWithValue(till),
        tillPrinterOnProvider.overrideWithValue(false),
        myPermissionsProvider.overrideWithValue(const {}),
        tillPrinterStoreProvider.overrideWithValue(DemoTillPrinterStore()),
        receiptSenderProvider.overrideWith((ref, s) => DemoReceiptPrinter()),
      ],
    );
    await _settle(tester);
    expect(find.byKey(const ValueKey('till-layout-key-0')), findsOneWidget, reason: 'the published layout is the one the till shows');
    expect(find.byKey(const ValueKey('till-layout-key-1')), findsNothing);

    // a sale opens, then a new layout is published and the till reads it again
    await session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l');
    await _settle(tester);
    expect(session.state.value.empty, isFalse);
    final current = (await store.published('ws-1', _till))!.version;
    await _publish(store, _layout('Front', second: true), current);
    ProviderScope.containerOf(tester.element(find.byType(TillKeysOrLayout))).invalidate(tillPublishedLayoutProvider((workspaceId: 'ws-1', tillId: _till)));
    await _settle(tester);
    expect(find.byKey(const ValueKey('till-layout-key-1')), findsNothing, reason: 'an open sale keeps the layout it opened with');
    expect(find.byKey(const ValueKey('till-layout-new')), findsNothing, reason: 'nothing is offered during a sale');

    // the sale closes: the new layout is offered, and shown once it is taken
    await session.remove(0);
    await _settle(tester);
    expect(find.byKey(const ValueKey('till-layout-new')), findsOneWidget);
    expect(find.byKey(const ValueKey('till-layout-key-1')), findsNothing, reason: 'offered, not pushed');
    await tester.tap(find.byKey(const ValueKey('till-layout-load-new')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('till-layout-key-1')), findsOneWidget, reason: 'the new layout once it is taken');
    expect(find.byKey(const ValueKey('till-layout-new')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
