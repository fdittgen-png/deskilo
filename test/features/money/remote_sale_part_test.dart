// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sales order that came from another server, on its page: who sent it, a line somebody has to choose an item for, confirming
// only when nothing is open, declining with a reason, every refusal in words, and nothing of it without the function or right.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/demo/data/purchases/demo_purchase_rules.dart' show demoRefused;
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_sale_part.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/recorded_other_servers.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart' show stockConfigCommandsProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _l10n = AppLocalizationsEn();
final _now = DateTime.utc(2026, 12, 3, 9);

const _aprons = StandaloneLine(
  description: 'Linen apron',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '24',
);

/// A plain item and one with two sizes.
const _items = [
  ServiceItem(id: 'mug', workspaceId: 'ws', name: 'Mug', priceCents: 900, active: true),
  ServiceItem(id: 'apron', workspaceId: 'ws', name: 'Apron', priceCents: 1900, active: true),
];

/// The stock behind the items: the apron comes in two sizes.
class _Stock extends Fake implements StockConfigCommands {
  @override
  Future<List<StockVariant>> variants(String workspaceId, String itemId) async => [
    if (itemId == 'apron')
      for (final (id, label) in const [('s', 'small'), ('l', 'large')])
        StockVariant(id: id, values: const {}, priceCents: null, active: true, label: label),
  ];
}

/// The order of the buyer in [state]: a clear line, and [doubtful] lines in doubt.
FakeRemoteOrders _server({RemoteOrderState state = RemoteOrderState.open, int doubtful = 0, RemoteOrderCheck? reason}) =>
    FakeRemoteOrders(now: () => _now, orders: [
      RemoteOrder(id: 'r', side: RemoteSide.seller, state: state, sentAt: _now, documentId: 'order-1', business: 'Nordlicht',
          fingerprint: 'f', reason: reason,
          delivery: (name: 'Nordlicht', street: 'Hafenweg 3', postalCode: '20457', city: 'Hamburg', country: 'DE'), lines: [
        const RemoteOrderLine(id: 'clear', description: 'Tea'),
        for (var i = 0; i < doubtful; i++)
          RemoteOrderLine(id: 'l$i', description: 'Apron for the kitchen $i', doubts: const [RemoteLineDoubt.variantMissing]),
      ]),
    ])
      ..itemHere = (id) async => switch (id) {
        'apron' => (name: 'Apron', variants: const {'s': 'small', 'l': 'large'}),
        'mug' => (name: 'Mug', variants: const <String, String>{}),
        _ => null,
      };

/// Shows [page], by default the part alone, with the list of the orders beside it.
Future<ProviderContainer> _pump(WidgetTester tester, FakeRemoteOrders server, {Widget? page, bool on = true, bool right = true,
    Size size = const Size(360, 800), double textScale = 1, Locale? locale, FakeCustomerOrderRepository? orders}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(
    tester,
    null,
    router: GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, _) =>
            page ?? const Scaffold(body: SingleChildScrollView(child: RemoteSalePart(workspaceId: 'ws', orderId: 'order-1'))),
      ),
      GoRoute(path: '/money/orders', builder: (_, _) => const Text('list-page')),
    ]),
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(remoteOrders: server),
      if (orders != null) customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      allServicesProvider.overrideWith((ref) async => _items),
      stockConfigCommandsProvider.overrideWithValue(_Stock()),
      enabledFeaturesSyncProvider.overrideWithValue({if (on) WorkspaceFeature.businessesOnOtherServers}),
      myPermissionsProvider.overrideWithValue({if (right) WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
    ],
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(Navigator).first));
}

/// The widget with [key].
Finder _by(String key) => find.byKey(ValueKey(key));

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_by(key));
  await tester.pumpAndSettle();
  await tester.tap(_by(key));
  await tester.pumpAndSettle();
}

void main() {
  for (final (size, scale, locale) in const [
    (Size(360, 800), 1.0, null),
    (Size(1200, 900), 1.0, null),
    (Size(360, 800), 2.0, Locale('de')),
    (Size(1200, 900), 2.0, Locale('de')),
  ]) {
    testWidgets('an item with two sizes asks for the size, then the order is confirmed: ${size.width.round()} px, text $scale', (tester) async {
      final AppLocalizations words = locale == null ? _l10n : AppLocalizationsDe();
      final server = _server(doubtful: 1);
      await _pump(tester, server, size: size, textScale: scale, locale: locale);
      expect(tester.widget<Text>(_by('remote-order-from')).data, contains('Nordlicht'));
      expect(find.text(words.otherOrderDoubtVariant), findsOneWidget);
      expect(find.text(words.otherOrderLinesOpen(1)), findsOneWidget);
      expect(_by('remote-order-confirm'), findsNothing);
      await _tap(tester, 'remote-line-choose-l0');
      await _tap(tester, 'remote-line-save');
      expect(find.text(words.otherOrderChooseMissing), findsWidgets);
      await tester.enterText(_by('remote-line-search'), 'apr');
      await tester.pumpAndSettle();
      expect(_by('remote-line-item-mug'), findsNothing);
      await _tap(tester, 'remote-line-item-apron');
      await _tap(tester, 'remote-line-save');
      expect(find.text(words.otherOrderChooseVariantMissing), findsWidgets);
      await _tap(tester, 'remote-line-variant');
      await tester.tap(find.text('large').last);
      await tester.pumpAndSettle();
      await _tap(tester, 'remote-line-save');
      expect(find.text(words.otherOrderChosenItem('Apron for the kitchen 0', 'Apron · large')), findsOneWidget);
      await _tap(tester, 'remote-order-confirm');
      expect(server.orders.single.state, RemoteOrderState.confirmed);
      expect(tester.widget<Text>(_by('remote-order-state')).data, contains(words.otherOrderConfirmed));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the page counts the open lines, and one can be sold as written', (tester) async {
    final server = _server(doubtful: 2);
    await _pump(tester, server);
    expect(find.text(_l10n.otherOrderLinesOpen(2)), findsOneWidget);
    await _tap(tester, 'remote-line-choose-l1');
    await _tap(tester, 'remote-line-as-written');
    await _tap(tester, 'remote-line-save');
    expect(find.text(_l10n.otherOrderChosenWritten('Apron for the kitchen 1')), findsOneWidget);
    expect(find.text(_l10n.otherOrderLinesOpen(1)), findsOneWidget);
    expect(_by('remote-order-confirm'), findsNothing);
  });

  testWidgets('declining asks for a reason, then the draft is gone and the list opens', (tester) async {
    final server = _server();
    await _pump(tester, server);
    await _tap(tester, 'remote-order-decline');
    await _tap(tester, 'remote-order-decline-confirm');
    expect(find.text(_l10n.otherOrderDeclineMissing), findsWidgets);
    expect(server.requests, isEmpty);
    await tester.enterText(_by('remote-order-decline-reason'), '  Sold out ');
    await _tap(tester, 'remote-order-decline-confirm');
    expect(server.orders.single.declinedBecause, 'Sold out');
    expect(find.text('list-page'), findsOneWidget);
  });

  testWidgets('after a lost answer confirming and declining send the same request again', (tester) async {
    final confirmed = _server()..refuseNext = const TransportFailure('lost');
    await _pump(tester, confirmed);
    await _tap(tester, 'remote-order-confirm');
    await _tap(tester, 'remote-order-confirm');
    expect((confirmed.requests.length, confirmed.requests.toSet().length), (2, 1));
    await tester.pumpWidget(const SizedBox.shrink());
    final declined = _server()..loseNext = const TransportFailure('lost');
    await _pump(tester, declined);
    await _tap(tester, 'remote-order-decline');
    await tester.enterText(_by('remote-order-decline-reason'), 'Sold out');
    await _tap(tester, 'remote-order-decline-confirm');
    await _tap(tester, 'remote-order-decline-confirm');
    expect((declined.requests.length, declined.requests.toSet().length), (2, 1));
    expect(find.text('list-page'), findsOneWidget);
  });

  testWidgets('each refusal of the answer is said in words; a changed draft names both ways out', (tester) async {
    for (final (code, words) in [
      (DkCode.dkr20, _l10n.refusalOtherOrderLinesOpen),
      (DkCode.dkr21, _l10n.refusalOtherOrderTerms),
      (DkCode.dkr22, _l10n.refusalOtherOrderState),
    ]) {
      await _pump(tester, _server()..refuseNext = demoRefused(code, 'x', const {'problem': 'draft'}));
      await _tap(tester, 'remote-order-confirm');
      expect(find.text(words), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    await _pump(tester, _server(doubtful: 1)..refuseNext = demoRefused(DkCode.dkr23, 'x', const {'problem': 'item'}));
    await _tap(tester, 'remote-line-choose-l0');
    await _tap(tester, 'remote-line-as-written');
    await _tap(tester, 'remote-line-save');
    expect(find.text(_l10n.refusalOtherOrderChoice), findsOneWidget);
  });

  testWidgets('an order that has to be checked says why until somebody looked at it', (tester) async {
    final server = _server(state: RemoteOrderState.check, reason: RemoteOrderCheck.linkEnded);
    await _pump(tester, server);
    expect(find.text(_l10n.otherOrderCheckEnded), findsOneWidget);
    await _tap(tester, 'remote-order-seen');
    expect(server.orders.single.seen, isTrue);
    expect(_by('remote-order-seen'), findsNothing);
  });

  testWidgets('nothing of it without the right to invoices', (tester) async {
    await _pump(tester, _server(), right: false);
    expect(_by('remote-sale-part'), findsNothing);
  });

  testWidgets('with the function off an order that waits is still confirmed here', (tester) async {
    final server = _server();
    await _pump(tester, server, on: false);
    await _tap(tester, 'remote-order-confirm');
    expect(server.orders.single.state, RemoteOrderState.confirmed);
  });

  testWidgets('the supplier reads where the goods go, and a film shows none of it', (tester) async {
    await _pump(tester, _server());
    expect(tester.widget<Text>(_by('remote-order-delivery')).data, _l10n.otherOrderDeliverTo('Nordlicht, Hafenweg 3, 20457 Hamburg, Germany'));
    final filmed = recordingRemoteOrder(_server().orders.single).delivery!;
    for (final said in ['Nordlicht', 'Hafenweg 3', '20457', 'Hamburg']) {
      expect('$filmed', isNot(contains(said)));
    }
  });

  testWidgets('on the page of the order the usual confirming does not stand beside it', (tester) async {
    for (final remote in const [true, false]) {
      final orders = FakeCustomerOrderRepository(clock: () => _now);
      final container = await _pump(
        tester,
        remote ? _server() : FakeRemoteOrders(now: () => _now),
        page: const CustomerOrderScreen(orderId: 'order-1'),
        orders: orders,
        size: const Size(1200, 900),
      );
      final workspaceId = container.read(currentWorkspaceProvider).value!.id;
      orders.seedDraft(workspaceId, subjectId: 'c-1', lines: const [_aprons], orderedOn: _now);
      container.invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')));
      await tester.pumpAndSettle();
      expect(_by('order-edit'), findsWidgets);
      expect(_by('order-confirm'), remote ? findsNothing : findsWidgets);
      expect(_by('remote-order-confirm'), remote ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
