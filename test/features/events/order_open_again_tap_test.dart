// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Order N is open again" in the feed leads to that order; who may not read orders is told so there.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoFirstSpaceId;
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/notification_feed.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/widgets/event_feed_facts.dart';
import 'package:deskilo/features/events/presentation/widgets/event_feed_tile.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// What the cancellation of a credit note writes about the order [orderId] it opened again.
WorkspaceEvent _openedAgain(String orderId) => WorkspaceEvent(
  id: 'e1',
  workspaceId: demoFirstSpaceId,
  type: EventType.invoiceVoid,
  action: EventAction.created,
  actorMemberId: 'ana',
  subjectMemberId: 'ana',
  payload: {
    'number': 'G-1',
    'order_opened_again': {'order_id': orderId, 'number': 'O-7'},
  },
  status: EventStatus.applied,
  createdAt: DateTime.utc(2026, 12, 20),
);

/// Shows the event of a Demo order in the feed and taps it; [refused]: the server refuses to read the order.
Future<void> _tap(WidgetTester tester, {bool refused = false}) async {
  final fixture = DemoFixture.build();
  final order = await demoCustomerOrders(fixture, DemoSpaceKey.home).saveDraft(
    demoFirstSpaceId,
    input: OrderDraftInput(
      subjectId: fixture.stores.home.billingCustomers.of(demoFirstSpaceId).first.subjectId,
      lines: const [
        StandaloneLine(
          description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
          supply: 'goods', itemId: 'demo-item-mugs',
        ),
      ],
      header: const CustomerOrderHeader({'delivery_mode': 'counter'}),
    ),
  );
  final facts = EventFeedFacts(
    filter: const NotificationFilterState(),
    groupingOn: false,
    feed: const [],
    waiting: const [],
    matchingPending: const [],
    hiddenPending: 0,
    attentionCount: 0,
    names: const {'ana': 'Ana'},
    targets: const {},
    currency: MoneyFormat('EUR', locale: null),
    decisions: const {},
    policies: const [],
    myMemberId: null,
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: EventFeedTile(event: _openedAgain(order.orderId), unread: false, facts: facts)),
      ),
      GoRoute(path: '/money/orders/:id', builder: (_, state) => CustomerOrderScreen(orderId: state.pathParameters['id']!)),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: const Size(900, 2400),
    overrides: [
      ...demoOverrides(fixture),
      if (refused)
        customerOrderProvider.overrideWith((ref, key) async => throw const OrderRefusal(OrderRefusalKind.notAllowed)),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(_en.eventOrderOpenAgain('O-7')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a tap on the order that is open again opens that order', (tester) async {
    await _tap(tester);
    expect(find.byType(CustomerOrderScreen), findsOneWidget);
    expect(find.text('Mugs'), findsOneWidget);
  });

  testWidgets('who may not read orders is told so on the page of the order, and sees nothing of it', (tester) async {
    await _tap(tester, refused: true);
    expect(find.text(_en.orderNotAllowedAction), findsOneWidget);
    expect(find.text('Mugs'), findsNothing);
  });
}
