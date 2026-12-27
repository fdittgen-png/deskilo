// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Of the order of rollers the Demo opens with, the Atelier reads three of five on their way and receives none of them until it
// records them, and Kessler Conseil, which sent them, reads its own day and delivery: on a phone and on a desk.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/real_async.dart';
import '../../helpers/screens/demo_journeys.dart' show pumpDemo;

const _rollers = 'Foam roller', _code = '6A12345678901';

/// The Atelier's own order of the rollers, from its store.
PurchaseOrder _purchase(DemoFixture fixture) => fixture.stores
    .at(DemoSpaceKey.home)
    .orders
    .orders
    .firstWhere((o) => o.lines.any((l) => l.description == _rollers));

/// A page and its transition, in bounded frames: the Demo keeps timers alive.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Goes to the page at [path] of the open Demo.
Future<void> _go(WidgetTester tester, String path) async {
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go(path);
  await _settle(tester);
}

/// Waits until [wanted] is on the page: a business opened for the first time is laid down in steps of real time, which the
/// bounded frames do not wait for.
Future<void> _until(WidgetTester tester, Finder wanted) async {
  await untilRealAndPumped(tester, () => wanted.evaluate().isNotEmpty, what: 'the page with $wanted');
  await _settle(tester);
  expect(wanted, findsOneWidget);
}

/// Brings the control [key] into sight and presses it.
Future<void> _press(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pump();
  await tester.tap(find.byKey(key));
  await _settle(tester);
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 1000)]) {
    final width = size.width.toInt();

    testWidgets('at $width the Atelier reads what is on its way and receives it', (tester) async {
      final fixture = (await pumpDemo(tester, openHub: false, size: size)).fixture;
      final order = _purchase(fixture);
      await _go(tester, '/money/purchase-orders/order/${order.id}');
      final card = find.byKey(const ValueKey('purchase-order-on-its-way'));
      for (final words in ['ON ITS WAY', '$_rollers: 3 pc', 'Tracking code: $_code']) {
        expect(find.descendant(of: card, matching: find.text(words)), findsOneWidget, reason: words);
      }
      expect(find.byKey(const ValueKey('purchase-order-seller-ships')), findsOneWidget);
      expect(_purchase(fixture).lines.single.receivedQuantity, ExactQuantity.zero, reason: 'nothing is received by itself');

      await _press(tester, ValueKey('purchase-order-receive-${order.reference}'));
      expect(find.byKey(const ValueKey('purchase-order-receive-shipped')), findsOneWidget);
      final typed = find.descendant(
        of: find.byKey(const ValueKey('purchase-order-receive-line-1')),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(typed).controller.text, '3', reason: 'the form starts with what was sent');
      await _press(tester, const ValueKey('purchase-order-receive-confirm'));
      expect(_purchase(fixture).lines.single.receivedQuantity, ExactQuantity.parse('3'));
      expect(find.text('ON ITS WAY'), findsNothing, reason: 'what was sent has arrived');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width Kessler Conseil reads its day and, delivering goods, what it sent and who reads it', (tester) async {
      final fixture = (await pumpDemo(tester, persona: DemoPersona.member, openHub: false, size: size)).fixture;
      final sales = await tester.runAsync(
        () => demoCustomerOrders(fixture, DemoSpaceKey.freelancer).orders(demoFreelancerSpaceId),
      );
      final sale = sales!.orders.firstWhere((o) => o.current?.lines.any((l) => l.description == _rollers) ?? false);
      final scope = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      await scope.read(activeWorkspaceIdProvider.notifier).select(demoFreelancerSpaceId);
      await _settle(tester);
      await _go(tester, '/money/orders/${sale.id}');
      await _until(tester, find.byKey(const ValueKey('order-ships-on')));
      expect(find.text('Ships on 16 May 2026'), findsOneWidget);
      expect(find.text('Goods delivered'), findsOneWidget, reason: 'the history has the delivery');
      expect(find.byKey(const ValueKey('purchase-order-on-its-way')), findsNothing, reason: 'the seller is told nothing');

      // the Demo opens Kessler Conseil without the stock; with it and the deliveries on, the page follows them
      await fixture.space(DemoSpaceKey.freelancer).workspaces.setFeatureFlags(demoFreelancerSpaceId, {
        WorkspaceFeature.stockManagement.dbKey: true,
        WorkspaceFeature.goodsDelivery.dbKey: true,
      });
      scope.invalidate(myWorkspacesProvider);
      await _until(tester, find.textContaining('Colissimo'));
      final track = find.byWidgetPredicate(
        (w) => switch (w.key) {
          ValueKey<String>(:final value) => value.startsWith('goods-delivery-track-'),
          _ => false,
        },
      );
      await _press(tester, tester.widget(track).key!);
      await _until(tester, find.byKey(const ValueKey('order-shipment-reader')));
      expect(tester.takeException(), isNull);
    });
  }
}
