// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card "Still needed" of an order's page. Whoever buys reads what is missing, chooses an offer and makes the
// purchase draft with one press; whoever only sells reads the figures and no price; an order whose goods are
// there shows no card. A refused draft leaves the others made.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/presentation/stock_config_text.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_journey.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
ExactQuantity _q(String text) => ExactQuantity.parse(text);

const _mugs = StandaloneLine(
  lineId: 'l-1', description: 'Mugs', quantity: '12', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '45',
  supply: 'goods');
const _bowls = StandaloneLine(
  lineId: 'l-2', description: 'Bowls', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '10');

/// A arrives two days before the wanted day and costs 200.00.
final _a = SupplyOffer(
  mappingId: 'm-a', supplierId: 's-a', supplierName: 'Supplier A', articleRef: 'A-1', preferred: true, quantity: _q('8'),
  purchaseUnit: 'piece', unitPriceCents: 2500, totalCents: 20000, currency: 'EUR', arrivesOn: DateTime(2026, 12, 22), daysLate: -2);

/// B is three days late and costs 16.00 less.
final _b = SupplyOffer(
  mappingId: 'm-b', supplierId: 's-b', supplierName: 'Supplier B', articleRef: 'B-1', preferred: false, quantity: _q('8'),
  purchaseUnit: 'piece', unitPriceCents: 2300, totalCents: 18400, currency: 'EUR', arrivesOn: DateTime(2026, 12, 27), daysLate: 3);

/// C is priced in another currency and names no day.
final _c = SupplyOffer(
  mappingId: 'm-c', supplierId: 's-c', supplierName: 'Supplier C', articleRef: 'C-1', preferred: false, quantity: _q('8'),
  purchaseUnit: 'piece', unitPriceCents: 2000, totalCents: 16000, currency: 'USD');

/// A line that needs [needed] with [available] there, [onOrder] on its way and [inDrafts] in purchase drafts.
OrderSupplyLine _line(
  String needed, {
  String id = 'l-1',
  String available = '4',
  String onOrder = '0',
  String inDrafts = '0',
  DateTime? expectedOn,
  List<SupplyOffer>? offers,
}) => OrderSupplyLine(
  lineId: id,
  itemId: 'item-$id',
  unit: 'piece',
  left: _q(needed) + _q(available) + _q(onOrder),
  available: _q(available),
  onOrder: _q(onOrder),
  expectedOn: expectedOn,
  needed: _q(needed),
  inDrafts: _q(inDrafts),
  offers: offers,
);

/// The orders of the Demo, whose need is what the test says.
class _Orders extends FakeCustomerOrderRepository {
  _Orders() : super(clock: () => DateTime(2026, 12, 20, 9));

  List<OrderSupplyLine> lines = const [];
  String? draftId;
  bool fails = false;
  int asked = 0;

  @override
  Future<OrderSupply?> supply(String workspaceId, String orderId) async {
    asked++;
    if (fails) throw StateError('no answer');
    return lines.isEmpty ? null : OrderSupply(orderId: orderId, lines: lines, draftId: draftId);
  }

  /// What the server says once a draft of [ids] was made: they stand in it and are offered no more.
  void drafted(Set<String> ids, String draft) {
    draftId = draftId == null ? draft : null;
    lines = [
      for (final l in lines)
        if (ids.contains(l.lineId)) _line(l.needed!.text, id: l.lineId, available: l.available!.text, inDrafts: l.needed!.text) else l,
    ];
  }
}

/// Why a supplier's draft is refused in a test.
const _putAway = StockConfigRefused('lines[0]', StockRefusal.mappingUnknown);

/// The stock's command as the app wires it to the page: it makes the drafts and refuses the suppliers in [refuses].
class _Reorder implements StockReorder {
  _Reorder(this._orders);

  final _Orders _orders;
  final calls = <({String supplier, List<ReplenishmentLine> lines, String request})>[];
  final refuses = <String>{};
  Completer<void>? gate;
  int withoutPrice = 0;

  @override
  Future<ReplenishmentDraft> createDraft(
    String workspaceId, {
    required String supplierId,
    required List<ReplenishmentLine> lines,
    required String requestId,
  }) async {
    calls.add((supplier: supplierId, lines: lines, request: requestId));
    await gate?.future;
    if (refuses.contains(supplierId)) throw _putAway;
    _orders.drafted({for (final l in lines) l.itemId.replaceFirst('item-', '')}, 'po-$supplierId');
    return (orderId: 'po-$supplierId', number: 'D-$supplierId', withoutPrice: withoutPrice);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Lets the reads and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester, [int times = 8]) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens an order of Mugs and Bowls at [width], for someone holding [rights], whose goods need [lines].
Future<(_Orders, _Reorder)> _open(
  WidgetTester tester, {
  required double width,
  required List<OrderSupplyLine> lines,
  String? draftId,
  bool fails = false,
  bool draft = false,
  bool reorder = true,
  bool seesFinances = true,
  Set<WorkspacePermission> rights = const {WorkspacePermission.managePurchases, WorkspacePermission.manageStock},
}) async {
  tester.view.physicalSize = Size(width, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final orders = _Orders()
    ..lines = lines
    ..draftId = draftId
    ..fails = fails;
  final maker = _Reorder(orders);
  final id = draft ? 'order-2' : 'order-1';
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => CustomerOrderScreen(orderId: id)),
      GoRoute(path: '/money/purchase-orders', builder: (_, _) => const Scaffold(body: Text('purchase-orders'))),
      GoRoute(path: '/money/purchase-orders/order/:id', builder: (_, s) => Scaffold(body: Text('draft-${s.pathParameters['id']}'))),
      GoRoute(path: '/stock/items/:id', builder: (_, s) => Text('item-page-${s.pathParameters['id']}')),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue({
        WorkspacePermission.issueInvoices,
        if (seesFinances) WorkspacePermission.viewFinances,
        ...rights,
      }),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.salesOrders,
        WorkspaceFeature.stockManagement,
        if (reorder) WorkspaceFeature.stockReorder,
        WorkspaceFeature.purchaseOrders,
      }),
      stockReorderProvider.overrideWithValue(maker),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  orders.seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_mugs, _bowls], orderedOn: DateTime(2026, 12, 14));
  await orders.saveDraft(workspaceId, input: const OrderDraftInput(subjectId: 'c-1', lines: [_mugs, _bowls]));
  container
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: id)))
    ..invalidate(orderSupplyProvider((workspaceId: workspaceId, orderId: id)));
  await _settle(tester);
  return (orders, maker);
}

final _card = find.byKey(const ValueKey('order-supply'));
final _make = find.byKey(const ValueKey('order-supply-make'));

/// The text [words] on the card.
Finder _says(String words) => find.descendant(of: _card, matching: find.text(words));

void main() {
  for (final width in [390.0, 1440.0]) {
    group('at ${width.toInt()}', () {
      testWidgets('who buys reads what is missing and chooses; the draft names the chosen article and opens', (tester) async {
        final (orders, maker) = await _open(tester, width: width, lines: [_line('8', offers: [_a, _b, _c])]);
        expect(_says(_en.orderSupplyTitle.toUpperCase()), findsOneWidget);
        expect(_says('8 of 12 still needed: 4 in stock'), findsOneWidget);
        expect(_says('8 pieces for €200.00'), findsOneWidget);
        expect(_says('Arrives Dec 22, 2026, 2 days before the wanted day'), findsOneWidget);
        expect(_says('Arrives Dec 27, 2026, 3 days late'), findsOneWidget);
        expect(_says('€16.00 less, 5 days later'), findsOneWidget);
        // another currency is shown and never compared
        expect(_says('Arrival unknown'), findsOneWidget);
        expect(find.descendant(of: _card, matching: find.textContaining('less')), findsOneWidget);
        expect(tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>)).groupValue, 'm-a');

        await tester.tap(find.byKey(const ValueKey('order-supply-offer-m-b')));
        await _settle(tester);
        await tester.tap(_make);
        await _settle(tester);
        final call = maker.calls.single;
        expect((call.supplier, call.lines.single.mappingId, call.lines.single.quantity.text, call.lines.single.itemId), ('s-b', 'm-b', '8', 'item-l-1'));
        expect(find.text('draft-po-s-b'), findsOneWidget);
        expect(find.text(_en.orderSupplyDraftsCreated(1, 'D-s-b')), findsOneWidget);
        expect(orders.lines.single.toOrder, ExactQuantity.zero);
      });

      testWidgets('who may not buy reads the figures: no offer, no button, no price in the card', (tester) async {
        // a server that sent offers all the same would not be shown them
        await _open(tester, width: width, lines: [_line('8', offers: [_a, _b])], rights: const {WorkspacePermission.viewStock});
        expect(_says('8 of 12 still needed: 4 in stock'), findsOneWidget);
        expect(find.textContaining('Supplier'), findsNothing);
        expect(find.textContaining('200.00'), findsNothing);
        expect(find.textContaining('184.00'), findsNothing);
        expect(_make, findsNothing);
      });

      testWidgets('the estimated contribution is a closed line without a figure, and none for who may not see costs', (tester) async {
        await _open(tester, width: width, lines: [_line('8')]);
        final contribution = find.byKey(const ValueKey('sales-contribution'));
        expect(contribution, findsOneWidget);
        expect(find.descendant(of: contribution, matching: find.textContaining('€')), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await _open(tester, width: width, lines: [_line('8')], seesFinances: false, rights: const {WorkspacePermission.viewStock});
        expect(_card, findsOneWidget);
        expect(find.text(_en.salesContributionTitle), findsNothing);
      });

      testWidgets('enough in stock shows no card; without a right over stock or purchases nothing is asked', (tester) async {
        await _open(tester, width: width, lines: [_line('0', available: '12')]);
        expect(_card, findsNothing);
        expect(find.text(_en.orderSupplyTitle.toUpperCase()), findsNothing);
        await tester.pumpWidget(const SizedBox());
        final (orders, _) = await _open(tester, width: width, lines: [_line('8')], rights: const {});
        expect((orders.asked, tester.any(_card)), (0, false));
      });

      testWidgets('a draft that holds everything: no offer and no button, a link to it, on a draft order too', (tester) async {
        await _open(tester, width: width, draft: true, lines: [_line('8', inDrafts: '8')], draftId: 'po-7');
        expect(_says('8 stand in a purchase draft already.'), findsOneWidget);
        expect(_make, findsNothing);
        await tester.tap(find.byKey(const ValueKey('order-supply-draft-l-1')));
        await _settle(tester);
        expect(find.text('draft-po-7'), findsOneWidget);
      });

      testWidgets('a line in another unit says so and nothing else; an item nobody sells leads to the item', (tester) async {
        await _open(tester, width: width, lines: [
          OrderSupplyLine(lineId: 'l-1', itemId: 'item-l-1', unit: 'crate', left: _q('2')),
          _line('2', id: 'l-2', available: '0', offers: const []),
        ]);
        expect(_says(_en.orderSupplyUnread), findsOneWidget);
        expect(_says('2 of 2 still needed'), findsOneWidget);
        expect(_says(_en.orderSupplyNoSupplier), findsOneWidget);
        expect(_make, findsNothing);
        await tester.tap(find.byKey(const ValueKey('order-supply-item-l-2')));
        await _settle(tester);
        expect(find.text('item-page-item-l-2'), findsOneWidget);
      });

      testWidgets('of two suppliers the second is refused: the first stays made, and the next press asks only for it', (tester) async {
        final (_, maker) = await _open(tester, width: width, lines: [
          _line('8', offers: [_a]),
          _line('2', id: 'l-2', available: '0', offers: [_b]),
        ]);
        maker.refuses.add('s-b');
        expect(find.byType(RadioGroup<String>), findsNothing, reason: 'one offer is nothing to choose from');
        expect(find.descendant(of: _make, matching: find.text('Create 2 purchase drafts')), findsOneWidget);
        await tester.tap(_make);
        await _settle(tester);
        expect(_says(_en.orderSupplyNotMade('Supplier B', stockProblemText(_en, _putAway))), findsOneWidget);
        expect(_says('8 stand in a purchase draft already.'), findsOneWidget);
        expect(find.descendant(of: _make, matching: find.text('Create purchase draft')), findsOneWidget);
        maker.refuses.clear();
        await tester.tap(_make);
        await _settle(tester);
        expect([for (final c in maker.calls) c.supplier], ['s-a', 's-b', 's-b']);
        expect(maker.calls[2].request, maker.calls[1].request, reason: 'the first try may have been lost, not refused');
        expect(find.text('draft-po-s-b'), findsOneWidget);
      });

      testWidgets('an answer that could not be read says so, and Try again reads it', (tester) async {
        final (orders, _) = await _open(tester, width: width, lines: [_line('8', offers: [_a])], fails: true);
        expect(find.text(_en.orderSupplyNotRead), findsOneWidget);
        expect(find.byKey(const ValueKey('order-lines')), findsOneWidget);
        orders.fails = false;
        await tester.tap(find.byKey(const ValueKey('order-supply-retry')));
        await _settle(tester);
        expect(_card, findsOneWidget);
      });
    });
  }

  testWidgets('where reorder points are off the offers are read only: nothing to choose and no button', (tester) async {
    await _open(tester, width: 1440, reorder: false, lines: [_line('8', offers: [_a, _b])]);
    expect(_says('Supplier A'), findsOneWidget);
    expect(_says('€16.00 less, 5 days later'), findsOneWidget);
    expect(find.byType(RadioGroup<String>), findsNothing);
    expect(_make, findsNothing);
  });

  testWidgets('two drafts lead to the list, the notice counts the lines without a price, and a second press waits', (tester) async {
    final (_, maker) = await _open(tester, width: 1440, lines: [
      _line('5', onOrder: '3', expectedOn: DateTime(2026, 12, 28), offers: [_a]),
      _line('2', id: 'l-2', available: '0', offers: [_b]),
    ]);
    expect(_says('5 of 12 still needed: 4 in stock, 3 on their way, first on Dec 28, 2026'), findsOneWidget);
    maker
      ..withoutPrice = 1
      ..gate = Completer<void>();
    await tester.tap(_make);
    await tester.pump();
    expect(tester.widget<OutlinedButton>(_make).onPressed, isNull);
    maker.gate!.complete();
    await _settle(tester);
    expect(maker.calls, hasLength(2));
    expect(find.text('purchase-orders'), findsOneWidget);
    expect(
      find.text(_en.orderSupplyNoticeWith(_en.orderSupplyDraftsCreated(2, 'D-s-a, D-s-b'), _en.stockReorderWithoutPrice(2))),
      findsOneWidget,
    );
  });

  testWidgets('in the Demo the order for Atelier Lumi shows the card; the press opens the draft, and the order says so', (tester) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    journey.root
        .read(pendingDemoLinkProvider.notifier)
        .hold(DemoLink.parse({'space': 'pezenas', 'persona': journey.persona.name, 'to': '/reserve'}));
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await _settle(tester, 25);
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final orders = (await tester.runAsync(() => container.read(customerOrderRepositoryProvider).orders('ws-1')))!.orders;
    final lumi = orders.firstWhere((o) => o.subjectId == 'demo-customer-lumi' && o.status == OrderStatus.confirmed);
    final router = container.read(routerProvider)..go('/money/orders/${lumi.id}');
    await _settle(tester, 25);
    expect(_card, findsOneWidget);
    await tester.ensureVisible(_make);
    await tester.tap(_make);
    await _settle(tester, 25);
    expect(router.state.uri.path, startsWith('/money/purchase-orders/order/'));
    router.go('/money/orders/${lumi.id}');
    await _settle(tester, 25);
    expect(find.descendant(of: _card, matching: find.textContaining('in a purchase draft already')), findsOneWidget);
    expect(_make, findsNothing);
  });
}
