// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's data outlives the scope that shows it: a change of person closes that scope and opens another over the same
// data. An order opens there as it did before, and so it does after another business was looked at.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoFirstSpaceId, demoSecondSpaceId;
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

/// A Demo with one draft order of mugs in its first business.
Future<({DemoFixture fixture, String orderId})> _demo() async {
  final fixture = DemoFixture.build();
  final saved = await demoCustomerOrders(fixture, DemoSpaceKey.home).saveDraft(
    demoFirstSpaceId,
    input: OrderDraftInput(
      subjectId: fixture.stores.home.billingCustomers.of(demoFirstSpaceId).first.subjectId,
      lines: const [_mugs],
      header: const CustomerOrderHeader({'delivery_mode': 'counter'}),
    ),
  );
  return (fixture: fixture, orderId: saved.orderId);
}

void main() {
  testWidgets('an order opens again after the scope that showed it was closed', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final demo = await _demo();
    for (var opened = 0; opened < 2; opened++) {
      await pumpApp(tester, CustomerOrderScreen(orderId: demo.orderId), overrides: demoOverrides(demo.fixture));
      await tester.pumpAndSettle();
      expect(find.text('Mugs'), findsOneWidget, reason: 'opened $opened times before');
      // the change of person: the scope goes, the data stays
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });

  test('an order is read from another business, and again after the way back', () async {
    final demo = await _demo();
    final container = ProviderContainer(overrides: demoOverrides(demo.fixture));
    addTearDown(container.dispose);
    final open = container.listen(customerOrderRepositoryProvider, (_, _) {});
    final customers = container.listen(billingCustomerRepositoryProvider, (_, _) {});
    Future<void> go(String space) async {
      await container.read(activeWorkspaceIdProvider.notifier).select(space);
      expect((await container.read(currentWorkspaceProvider.future))?.id, space);
      customers.read();
    }

    await go(demoFirstSpaceId);
    expect((await open.read().orderById(demoFirstSpaceId, demo.orderId)).draft?.lines, hasLength(1));
    await go(demoSecondSpaceId);
    final first = demoCustomerOrders(demo.fixture, DemoSpaceKey.home);
    expect((await first.orderById(demoFirstSpaceId, demo.orderId)).draft?.lines, hasLength(1));
    await go(demoFirstSpaceId);
    expect((await open.read().orderById(demoFirstSpaceId, demo.orderId)).draft?.lines, hasLength(1));
  });
}
