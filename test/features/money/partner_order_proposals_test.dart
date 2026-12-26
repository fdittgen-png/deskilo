// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a linked business sent waits on top of the list it adds to: quotes over the purchase orders, orders of a
// customer over the sales orders. It is read with what changed, accepted once whatever happens to the answer, or sent
// back with a reason, on a phone and at the desk.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/me/providers/my_waiting_provider.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/orders/counterpart_proposal_sheet.dart';
import 'package:deskilo/features/money/presentation/orders/counterpart_send_back.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_orders_screen.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/money_catalogue_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_my_waiting.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(390, 844), _desk = Size(1440, 900);

/// Five mats, then three of them with six blocks: 3,500.00 and 3,114.00 net.
const _first = CounterpartTerms(
  reference: 'Q-7',
  currency: 'EUR',
  netCents: 350000,
  lines: [CounterpartLine(id: 'l1', description: 'Mats', quantity: 5, unitPriceCents: 70000, articleCode: 'M-1')],
);
final _second = CounterpartTerms(
  reference: 'Q-7',
  currency: 'EUR',
  netCents: 311400,
  wantedOn: DateTime(2027, 1, 15),
  validUntil: DateTime(2027, 1, 10),
  lines: const [
    CounterpartLine(id: 'l1', description: 'Mats', quantity: 3, unitPriceCents: 70000, articleCode: 'M-1'),
    CounterpartLine(id: 'l2', description: 'Blocks', quantity: 6, unitPriceCents: 16900),
  ],
);

/// What happens to the first acceptance on its way.
enum _Way { arrives, lostBefore, lostAfter }

/// The shared orders behind a page. The first acceptance can be lost before the server hears it, or its answer after.
class _Shared extends FakeCounterpartRepository {
  _Shared(this.way, this.made, this.items)
    : super(
        names: (id) => 'Coworkonti',
        clock: () => DateTime(2026, 12, 22),
        make: (_, proposal, request) async {
          made.add(request);
          return proposal.side == CounterpartSide.buyer
              ? (kind: CounterpartKind.purchaseOrder, documentId: 'po-${made.length}')
              : (kind: CounterpartKind.salesOrder, documentId: 'so-${made.length}');
        },
        makeItem: (workspaceId, _, line) async {
          items.add(
            ServiceItem(id: 'item-${items.length + 1}', workspaceId: workspaceId, name: line.description, priceCents: 0, active: true),
          );
          return items.last.id;
        },
      );

  final _Way way;

  /// The requests an order was made for.
  final List<String> made;

  /// The items that were made of lines.
  final List<ServiceItem> items;

  /// The requests that were asked, the lost ones too.
  final List<String> asked = [];
  bool readFails = false;

  @override
  Future<List<Counterpart>?> of(String workspaceId) async =>
      readFails ? throw Exception('Connection refused') : super.of(workspaceId);

  @override
  Future<MadeCounterpart> accept(String workspaceId, String id, {required int version, required String requestId}) async {
    asked.add(requestId);
    final lost = asked.length == 1;
    if (lost && way == _Way.lostBefore) throw Exception('Connection closed before full header was received');
    final made = await super.accept(workspaceId, id, version: version, requestId: requestId);
    if (lost && way == _Way.lostAfter) throw Exception('Connection closed before full header was received');
    return made;
  }
}

/// A list of orders with what waits above it.
class _Lists {
  _Lists(this.shared, this.workspaceId, this.container, this.waiting);

  final _Shared shared;
  final String workspaceId;
  final ProviderContainer container;
  final FakeMyWaiting waiting;

  /// The linked business sends [terms] of its quote, or of its purchase order.
  String receive(
    CounterpartTerms terms, {
    CounterpartKind kind = CounterpartKind.quote,
    int revision = 1,
    Set<String> services = const {},
  }) => shared.seed(
    between: kind == CounterpartKind.purchaseOrder
        ? (seller: workspaceId, buyer: 'partner')
        : (seller: 'partner', buyer: workspaceId),
    kind: kind,
    documentId: 'sent-1',
    terms: terms,
    revision: revision,
    services: services,
  );
}

/// Lets the reads and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the purchase orders, or with [sells] the sales orders, in [size].
Future<_Lists> _open(
  WidgetTester tester,
  Size size, {
  bool sells = false,
  bool on = true,
  _Way way = _Way.arrives,
  Set<WorkspacePermission> may = const {
    WorkspacePermission.issueInvoices,
    WorkspacePermission.viewFinances,
    WorkspacePermission.managePurchases,
  },
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final today = DateTime(2026, 12, 22);
  final shared = _Shared(way, [], []);
  final waiting = FakeMyWaiting();
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      initialLocation: sells ? '/money/orders' : '/money/purchase-orders',
      routes: [
        GoRoute(
          path: '/money/purchase-orders',
          builder: (_, _) => const PurchaseOrdersScreen(),
          routes: [GoRoute(path: 'order/:id', builder: (_, s) => Text('page of ${s.pathParameters['id']}'))],
        ),
        GoRoute(
          path: '/money/orders',
          builder: (_, _) => const CustomerOrdersScreen(),
          routes: [GoRoute(path: ':id', builder: (_, s) => Text('page of ${s.pathParameters['id']}'))],
        ),
      ],
    ),
    overrides: [
      ...standardTestOverrides(waiting: waiting),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.salesOrders,
          WorkspaceFeature.customerQuotes,
          WorkspaceFeature.billingCustomers,
          WorkspaceFeature.purchases,
          WorkspaceFeature.purchaseOrders,
          if (on) WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      purchaseOrderRepositoryProvider.overrideWithValue(
        FakePurchaseOrderRepository(suppliers: () => const [], services: () => const [], now: () => today),
      ),
      customerOrderRepositoryProvider.overrideWithValue(FakeCustomerOrderRepository(clock: () => today)),
      counterpartRepositoryProvider.overrideWithValue(shared),
      allServicesProvider.overrideWith((ref) async => [...shared.items]),
      myPermissionsProvider.overrideWithValue(may),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  return _Lists(shared, container.read(currentWorkspaceProvider).value!.id, container, waiting);
}

/// Reads the shared orders of the page again.
Future<void> _again(WidgetTester tester, _Lists page) async {
  page.container.invalidate(counterpartsProvider);
  await _settle(tester);
}

/// Touches the control [key] after bringing it into view.
Future<void> _tap(WidgetTester tester, String key) async {
  final control = find.byKey(ValueKey(key));
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
  await _settle(tester);
}

/// The list row of the proposal [id].
Finder _row(String id) => find.byKey(ValueKey('counterpart-proposal-$id'));
final _waits = find.byKey(const ValueKey('counterpart-proposals'));

/// Finds [words] in the line [id] of an open proposal.
Finder _inLine(String id, String words) =>
    find.descendant(of: find.byKey(ValueKey('counterpart-line-$id')), matching: find.textContaining(words));

void main() {
  for (final size in const [_phone, _desk]) {
    final at = size.width.round();

    testWidgets('a quote sent twice is read with what changed and becomes one order at $at', (tester) async {
      final page = await _open(tester, size);
      expect(_waits, findsNothing);
      page.receive(_first);
      final id = page.receive(_second, revision: 2);
      await _again(tester, page);
      expect(find.descendant(of: _row(id), matching: find.textContaining('Coworkonti')), findsOneWidget);
      expect(find.descendant(of: _row(id), matching: find.textContaining('Q-7')), findsOneWidget);
      expect(find.descendant(of: _row(id), matching: find.textContaining('3,114.00')), findsOneWidget);
      expect(find.descendant(of: _row(id), matching: find.textContaining('Wanted by')), findsOneWidget);

      await tester.tap(_row(id));
      await _settle(tester);
      expect(find.textContaining('Mats: quantity 3, was 5'), findsOneWidget);
      expect(find.textContaining('Line added: Blocks'), findsOneWidget);
      expect(find.textContaining('was €3,500.00'), findsOneWidget);
      expect(find.textContaining('Makes your purchase order over €3,114.00 net and tells Coworkonti'), findsOneWidget);
      final versions = find.textContaining(RegExp('^Version'));
      expect(tester.widget<Text>(versions.at(1)).data, startsWith('Version 2'), reason: 'the current one is on top');

      await _tap(tester, 'counterpart-accept');
      expect(page.shared.made, hasLength(1));
      expect(_waits, findsNothing, reason: 'what was answered waits no more');
      await _tap(tester, 'counterpart-open');
      expect(find.text('page of po-1'), findsOneWidget);
    });

    testWidgets('an order of a customer becomes the draft of a sales order at $at', (tester) async {
      final page = await _open(tester, size, sells: true);
      final id = page.receive(_first, kind: CounterpartKind.purchaseOrder);
      await _again(tester, page);
      await tester.tap(_row(id));
      await _settle(tester);
      expect(find.text('Send back'), findsOneWidget);
      expect(find.textContaining('Makes a draft of a sales order'), findsOneWidget);
      expect(find.byKey(const ValueKey('counterpart-versions')), findsNothing, reason: 'one version changed nothing');
      await _tap(tester, 'counterpart-accept');
      await _tap(tester, 'counterpart-open');
      expect(find.text('page of so-1'), findsOneWidget);
    });
  }

  testWidgets('an acceptance that never arrived is pressed again as the same one', (tester) async {
    final page = await _open(tester, _phone, way: _Way.lostBefore);
    final id = page.receive(_first);
    await _again(tester, page);
    await tester.tap(_row(id));
    await _settle(tester);
    await _tap(tester, 'counterpart-accept');
    expect(find.textContaining('Press again: nothing is done twice'), findsOneWidget);
    await _tap(tester, 'counterpart-accept');
    expect(page.shared.asked.toSet(), hasLength(1));
    expect(page.shared.made, hasLength(1));
    expect(find.byKey(const ValueKey('counterpart-open')), findsOneWidget);
  });

  testWidgets('an acceptance whose answer was lost shows the order it made', (tester) async {
    final page = await _open(tester, _phone, way: _Way.lostAfter);
    final id = page.receive(_first);
    await _again(tester, page);
    await tester.tap(_row(id));
    await _settle(tester);
    await _tap(tester, 'counterpart-accept');
    expect(page.shared.made, hasLength(1));
    expect(find.text('Accepted. Your order is made.'), findsOneWidget);
    await _tap(tester, 'counterpart-open');
    expect(find.text('page of po-1'), findsOneWidget);
  });

  testWidgets('a change is asked for with a reason, and what waits is read again', (tester) async {
    final page = await _open(tester, _phone);
    final id = page.receive(_first);
    await _again(tester, page);
    page.container.listen(myWaitingProvider, (_, _) {});
    await _settle(tester);
    final reads = page.waiting.reads;
    await tester.tap(_row(id));
    await _settle(tester);
    await _tap(tester, 'counterpart-send-back');
    await _tap(tester, 'counterpart-reason-send');
    expect(find.text('Write what should change.'), findsOneWidget);
    expect((await page.shared.of(page.workspaceId))!.single.state, CounterpartState.proposed);
    await tester.enterText(find.byKey(const ValueKey('counterpart-reason')), 'Three mats are enough');
    await _tap(tester, 'counterpart-reason-send');
    final row = (await page.shared.of('partner'))!.single;
    expect((row.state, row.reason), (CounterpartState.refused, 'Three mats are enough'));
    expect(find.text('Sent back to Coworkonti.'), findsOneWidget);
    expect(_waits, findsNothing);
    expect(find.byKey(const ValueKey('counterpart-accept')), findsNothing, reason: 'the sheet is closed');
    expect(page.waiting.reads, greaterThan(reads));
  });

  testWidgets('a proposal that changed while it was open is said and accepted by the second tap only', (tester) async {
    final page = await _open(tester, _phone);
    final id = page.receive(_first);
    await _again(tester, page);
    await tester.tap(_row(id));
    await _settle(tester);
    page.receive(_second, revision: 2);
    await _tap(tester, 'counterpart-accept');
    expect(page.shared.made, isEmpty);
    expect(find.textContaining('sent a new version while this was open'), findsOneWidget);
    expect(find.textContaining('Makes your purchase order over €3,114.00'), findsOneWidget);
    await _tap(tester, 'counterpart-accept');
    expect(page.shared.made, hasLength(1));
  });

  for (final size in const [_phone, _desk]) {
    testWidgets('a line becomes an item with one tap, and says which, at ${size.width.round()}', (tester) async {
      final page = await _open(tester, size);
      final id = page.receive(_second);
      await _again(tester, page);
      await tester.tap(_row(id));
      await _settle(tester);
      expect(_inLine('l1', 'no article code'), findsNothing);
      expect(_inLine('l2', 'no article code'), findsOneWidget);
      await _tap(tester, 'counterpart-add-item-l1');
      expect(page.shared.items.single.name, 'Mats');
      expect(_inLine('l1', 'Your item: Mats'), findsOneWidget);
      expect(find.byKey(const ValueKey('counterpart-add-item-l1')), findsNothing);
      expect(find.byKey(const ValueKey('counterpart-add-item-l2')), findsOneWidget);
      expect(find.byKey(const ValueKey('counterpart-accept')), findsOneWidget, reason: 'nothing was answered by it');
    });
  }

  testWidgets('an item added after the order was sent says that the order keeps its line', (tester) async {
    final page = await _open(tester, _phone);
    final id = page.receive(_first);
    await _again(tester, page);
    await tester.tap(_row(id));
    await _settle(tester);
    await _tap(tester, 'counterpart-accept');
    await _tap(tester, 'counterpart-add-item-l1');
    expect(_inLine('l1', 'The order that was sent keeps its line'), findsOneWidget);
    expect(_inLine('l1', 'Your item: Mats'), findsOneWidget);
  });

  testWidgets('an item added to a draft that was changed since says what is left to do', (tester) async {
    final page = await _open(tester, _phone);
    final id = page.receive(_first, kind: CounterpartKind.salesOrder);
    await _again(tester, page);
    await tester.tap(_row(id));
    await _settle(tester);
    await _tap(tester, 'counterpart-accept');
    await _tap(tester, 'counterpart-add-item-l1');
    expect(_inLine('l1', 'Add the item to its line there yourself'), findsOneWidget);
  });

  testWidgets('a service offers no item, and an item of an older version is refused', (tester) async {
    final page = await _open(tester, _phone);
    final id = page.receive(_second, services: {'l1'});
    await _again(tester, page);
    await tester.tap(_row(id));
    await _settle(tester);
    expect(find.byKey(const ValueKey('counterpart-add-item-l1')), findsNothing);
    page.receive(_first, revision: 2, services: {'l1'});
    await _tap(tester, 'counterpart-add-item-l2');
    expect(page.shared.items, isEmpty);
    expect(find.textContaining('sent a new version while this was open'), findsOneWidget);
  });

  testWidgets('the selling side adds no item from a line', (tester) async {
    final page = await _open(tester, _phone, sells: true);
    final id = page.receive(_first, kind: CounterpartKind.purchaseOrder);
    await _again(tester, page);
    await tester.tap(_row(id));
    await _settle(tester);
    expect(find.byKey(const ValueKey('counterpart-accept')), findsOneWidget);
    expect(find.byKey(const ValueKey('counterpart-add-item-l1')), findsNothing);
    expect(_inLine('l1', 'article code'), findsNothing);
  });

  testWidgets('read on its own order, an accepted proposal has no way to that order', (tester) async {
    final page = await _open(tester, _phone);
    final id = page.receive(_first);
    await _again(tester, page);
    await page.shared.accept(page.workspaceId, id, version: 1, requestId: 'r-1');
    await _again(tester, page);
    final agreed = page.container.read(counterpartsProvider(page.workspaceId)).value!.single;
    unawaited(
      showCounterpartProposal(
        tester.element(find.byType(PurchaseOrdersScreen)),
        workspaceId: page.workspaceId,
        proposal: agreed,
        onItsOrder: true,
      ),
    );
    await _settle(tester);
    expect(find.byKey(const ValueKey('counterpart-stands')), findsOneWidget);
    expect(find.byKey(const ValueKey('counterpart-open')), findsNothing);
    expect(find.byKey(const ValueKey('counterpart-add-item-l1')), findsOneWidget, reason: 'an item can still be made');
  });

  testWidgets('a reason that is not sent leaves the proposal waiting', (tester) async {
    final page = await _open(tester, _phone);
    page.receive(_first);
    await _again(tester, page);
    final asked = askCounterpartReason(
      tester.element(find.byType(PurchaseOrdersScreen)),
      workspaceId: page.workspaceId,
      proposal: page.container.read(counterpartsProvider(page.workspaceId)).value!.single,
      name: 'Kessler Conseil',
      action: 'Send back',
    );
    await _settle(tester);
    expect(find.byKey(const ValueKey('counterpart-reason')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(await asked, isNull);
    expect((await page.shared.of(page.workspaceId))!.single.state, CounterpartState.proposed);
  });

  testWidgets('what was answered waits no more', (tester) async {
    final page = await _open(tester, _phone);
    final id = page.receive(_first);
    await _again(tester, page);
    expect(_waits, findsOneWidget);
    final sent = (await page.shared.of(page.workspaceId))!.single;
    await page.shared.refuse(page.workspaceId, id, version: sent.version, reason: 'Fewer', requestId: 'r');
    await _again(tester, page);
    expect(_waits, findsNothing);
  });

  testWidgets('the heading of what waits opens its section of the guide', (tester) async {
    final page = await _open(tester, _phone);
    page.receive(_first);
    await _again(tester, page);
    final help = find.descendant(of: _waits, matching: find.byType(HelpDot));
    expect(tester.widget<HelpDot>(help).anchor, 'user.money.orders.received');
  });

  testWidgets('without the feature nothing waits', (tester) async {
    final off = await _open(tester, _phone, on: false);
    off.receive(_first);
    await _again(tester, off);
    expect(_waits, findsNothing);
  });

  testWidgets('whoever only reads the orders is shown no proposal', (tester) async {
    final reader = await _open(tester, _phone, may: const {WorkspacePermission.viewFinances});
    reader.receive(_first);
    await _again(tester, reader);
    expect(_waits, findsNothing);
  });

  testWidgets('proposals that cannot be read are said, and the orders stay', (tester) async {
    final page = await _open(tester, _phone);
    page.shared.readFails = true;
    await _again(tester, page);
    expect(find.byKey(const ValueKey('counterpart-proposals-retry')), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-orders-empty')), findsOneWidget);
    page.shared.readFails = false;
    page.receive(_first);
    await _tap(tester, 'counterpart-proposals-retry');
    expect(_waits, findsOneWidget);
  });
}
