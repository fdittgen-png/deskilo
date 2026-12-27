// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business asks its linked supplier to change on an order that was sent: other quantities, a line less or more,
// another day. And who reads the reason of a cancellation, on the forms that ask for one.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/presentation/orders/counterpart_wish_sheet.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_record.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(390, 844), _desk = Size(1440, 900);

/// The order as it was sent: ten mats, of which [arrived] came, and two lamps.
PurchaseOrder _order({PurchaseOrderState state = PurchaseOrderState.sent, String arrived = '0'}) => PurchaseOrder(
  id: 'doc',
  reference: '2026-0004',
  supplierId: 'supplier',
  supplierName: 'Boismont',
  state: state,
  currency: 'EUR',
  revision: 3,
  expectedOn: DateTime(2027, 1, 15),
  lines: [
    PurchaseOrderLine(
      lineNo: 1,
      description: 'Mats',
      quantity: 10,
      unitPriceCents: 1000,
      receivedQuantity: ExactQuantity.parse(arrived),
    ),
    PurchaseOrderLine(lineNo: 2, description: 'Lamps', quantity: 2, unitPriceCents: 500),
  ],
);

/// What a document of the order states.
final _statement = CounterpartStatement(
  state: CounterpartDocumentState.stands,
  digest: 'd1',
  terms: CounterpartTerms(
    reference: 'PO-4',
    currency: 'EUR',
    netCents: 11000,
    wantedOn: DateTime(2027, 1, 15),
    lines: const [
      CounterpartLine(id: 'mats', description: 'Mats', quantity: 10, unitPriceCents: 1000),
      CounterpartLine(id: 'lamps', description: 'Lamps', quantity: 2, unitPriceCents: 500),
    ],
  ),
);

/// A server with the order above, shared. It keeps each wish with its request, loses the first answer where [loses] is
/// set, and refuses with [refusal].
class _Server implements CounterpartRepository {
  _Server({this.stands = true, this.loses = false, this.refusal, this.asks = const [], this.kind = CounterpartKind.purchaseOrder});

  /// Whether the link of the two businesses stands.
  final bool stands;
  final bool loses;
  PostgrestException? refusal;

  /// What waits for an answer.
  final List<CounterpartAsk> asks;

  /// The document of the open business.
  final CounterpartKind kind;

  /// The wishes in order.
  final List<({int revision, List<CounterpartWish> lines, DateTime? wantedOn, String request})> wishes = [];

  @override
  Future<List<Counterpart>?> of(String workspaceId) async => [
    Counterpart(
      id: 'c1',
      side: kind == CounterpartKind.purchaseOrder ? CounterpartSide.buyer : CounterpartSide.seller,
      partner: 'Boismont',
      partnerId: 'partner',
      origin: CounterpartKind.salesOrder,
      received: true,
      state: stands ? CounterpartState.linked : CounterpartState.ended,
      version: 1,
      revision: 1,
      terms: _statement.terms!,
      proposedAt: DateTime(2026, 12, 22),
      accepted: true,
      documents: {kind: kind == CounterpartKind.purchaseOrder ? 'doc' : 'order-1'},
      sync: CounterpartSync(
        state: asks.isEmpty ? CounterpartSyncState.inSync : CounterpartSyncState.pendingSeller,
        asks: asks,
        mine: _statement,
        theirs: stands ? _statement : null,
      ),
    ),
  ];

  @override
  Future<void> wish(
    String workspaceId,
    String id, {
    required int revision,
    required List<CounterpartWish> lines,
    required DateTime? wantedOn,
    required String requestId,
  }) async {
    wishes.add((revision: revision, lines: lines, wantedOn: wantedOn, request: requestId));
    if (refusal case final refused?) throw refused;
    if (loses && wishes.length == 1) throw Exception('Connection closed before full header was received');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Lets the reads and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the page of [order] in [size] over [server]; [may] are the rights of the open person.
Future<void> _open(
  WidgetTester tester,
  _Server server, {
  PurchaseOrder? order,
  Size size = _phone,
  Set<WorkspacePermission> may = const {WorkspacePermission.managePurchases},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final shown = order ?? _order();
  // another opening starts from nothing: no form of the one before, and nothing it read
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    PurchaseOrderRecord(key: UniqueKey(), orderId: shown.id),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.purchases,
          WorkspaceFeature.purchaseOrders,
          WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      purchaseOrderRepositoryProvider.overrideWithValue(
        FakePurchaseOrderRepository(suppliers: () => const [], services: () => const [], now: () => kTestNow),
      ),
      purchaseOrdersProvider.overrideWith((ref, workspaceId) async => [shown]),
      counterpartRepositoryProvider.overrideWithValue(server),
      partyLinksProvider.overrideWith((ref, key) async => const []),
      myPermissionsProvider.overrideWithValue(may),
    ],
  );
  await _settle(tester);
}

/// The part of the page with [key].
Finder _key(String key) => find.byKey(ValueKey(key));

final _wish = _key('counterpart-wish'), _submit = _key('counterpart-wish-send');

/// Presses [button] and lets its answer arrive.
Future<void> _press(WidgetTester tester, Finder button) async {
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await _settle(tester);
}

/// Types [text] into the field with [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_key(key));
  await tester.enterText(find.descendant(of: _key(key), matching: find.byType(EditableText)), text);
  await tester.pump();
}

void main() {
  for (final size in [_phone, _desk]) {
    testWidgets('other quantities, a line less and a line more are asked once at ${size.width}', (tester) async {
      final server = _Server();
      await _open(tester, server, size: size);
      await _press(tester, _wish);
      await _type(tester, 'counterpart-wish-qty-0', '12');
      await _press(tester, _key('counterpart-wish-remove-1'));
      await _press(tester, _key('counterpart-wish-add'));
      await _type(tester, 'counterpart-wish-desc-2', 'Hooks');
      await _type(tester, 'counterpart-wish-qty-2', '1.5');
      expect(tester.takeException(), isNull);
      await _press(tester, _submit);
      expect(_submit, findsNothing, reason: 'the form closes over what was asked');
      final asked = server.wishes.single;
      expect((asked.revision, asked.wantedOn), (3, DateTime(2027, 1, 15)));
      expect(
        [for (final l in asked.lines) (l.id, l.quantity, l.description)],
        [('mats', 12, ''), (null, 1.5, 'Hooks')],
      );
    });
  }

  testWidgets('the form opens its own section of the guide', (tester) async {
    await _open(tester, _Server());
    await _press(tester, _wish);
    final help = find.descendant(of: find.byType(AppFormSheet), matching: find.byType(HelpDot));
    expect(tester.widget<HelpDot>(help).anchor, 'user.money.orders.wish');
  });

  testWidgets('what cannot be asked is said at its field and nothing is sent', (tester) async {
    final server = _Server();
    await _open(tester, server, order: _order(state: PurchaseOrderState.partlyReceived, arrived: '4'));
    await _press(tester, _wish);
    expect(_key('counterpart-wish-remove-0'), findsNothing, reason: 'mats have arrived');
    await _press(tester, _submit);
    expect(_key('counterpart-wish-send'), findsOneWidget, reason: 'nothing was changed');
    for (final typed in ['3', '0', '', '1.1234567']) {
      await _type(tester, 'counterpart-wish-qty-0', typed);
      await _press(tester, _submit);
      expect(_submit, findsOneWidget, reason: typed);
    }
    expect(server.wishes, isEmpty);
    await _type(tester, 'counterpart-wish-qty-0', '4');
    await _press(tester, _submit);
    expect(server.wishes.single.lines.first.quantity, 4);
  });

  testWidgets('a line on a bill is said at that line, also when it was taken out', (tester) async {
    final server = _Server(
      refusal: const PostgrestException(message: 'line 2 is billed', code: DkCode.dkq19, details: 'line_2_billed:F-77'),
    );
    await _open(tester, server);
    await _press(tester, _wish);
    await _type(tester, 'counterpart-wish-qty-1', '1');
    await _press(tester, _submit);
    expect(find.descendant(of: _key('counterpart-wish-line-1'), matching: find.textContaining('F-77')), findsOneWidget);
    await _press(tester, _key('counterpart-wish-remove-1'));
    await _press(tester, _submit);
    expect(find.descendant(of: _key('counterpart-wish-line-1'), matching: find.textContaining('F-77')), findsOneWidget);
    server.refusal = null;
    await _press(tester, _key('counterpart-wish-keep-1'));
    await _type(tester, 'counterpart-wish-qty-0', '11');
    await _press(tester, _submit);
    expect(_submit, findsNothing);
    expect(server.wishes.last.lines, hasLength(2));
  });

  testWidgets('a form that is left without sending asks nothing', (tester) async {
    final server = _Server();
    await _open(tester, server);
    final order = (await server.of('ws'))!.single;
    var ended = false;
    final asked = showCounterpartWish(
      tester.element(_key('counterpart-card')),
      workspaceId: 'ws',
      order: order,
      purchase: _order(),
      name: 'Boismont',
    ).whenComplete(() => ended = true);
    await _settle(tester);
    expect(_submit, findsOneWidget);
    await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
    await _settle(tester);
    expect(ended, isTrue);
    expect(await asked, isNull);
    expect(server.wishes, isEmpty);
  });

  testWidgets('after a lost answer the same wish goes under the same request', (tester) async {
    final server = _Server(loses: true);
    await _open(tester, server);
    await _press(tester, _wish);
    await _type(tester, 'counterpart-wish-qty-0', '12');
    await _press(tester, _submit);
    expect(_submit, findsOneWidget);
    await _press(tester, _submit);
    expect(server.wishes, hasLength(2));
    expect(server.wishes.first.request, server.wishes.last.request);
    expect(_submit, findsNothing);
  });

  testWidgets('a second change starts from the one that waits, and the order as it stands takes that one back', (tester) async {
    final server = _Server(
      asks: [
        CounterpartAsk(
          id: 'a1',
          number: 1,
          side: CounterpartSide.buyer,
          kind: CounterpartAskKind.revise,
          madeAt: DateTime(2026, 12, 23),
          terms: const CounterpartTerms(
            reference: 'PO-4',
            currency: 'EUR',
            netCents: 0,
            lines: [
              CounterpartLine(id: 'mats', description: 'Mats', quantity: 8, unitPriceCents: 1000),
              CounterpartLine(id: 'new', description: 'Hooks', quantity: 3, unitPriceCents: 0, priced: false, unitCode: 'box'),
            ],
          ),
        ),
      ],
    );
    await _open(tester, server);
    await _press(tester, _wish);
    await _press(tester, _submit);
    expect(
      [for (final l in server.wishes.single.lines) (l.id, l.quantity, l.description, l.unit)],
      [('mats', 8, '', ''), (null, 3, 'Hooks', 'box')],
    );
    expect(server.wishes.single.wantedOn, isNull);

    await _press(tester, _wish);
    await _type(tester, 'counterpart-wish-qty-0', '10');
    await _press(tester, _key('counterpart-wish-keep-1'));
    await _press(tester, _key('counterpart-wish-remove-2'));
    await _press(tester, _submit);
    expect([for (final l in server.wishes.last.lines) (l.id, l.quantity)], [('mats', 10), ('lamps', 2)]);
  });

  testWidgets('the forms that cancel a shared sales order or close its rest say who reads the reason', (tester) async {
    for (final (stands, action, confirm, delivered) in [
      (true, 'order-cancel', 'order-cancel-confirm', null),
      (false, 'order-cancel', 'order-cancel-confirm', null),
      (true, 'order-close-rest', 'close-rest-confirm', '4'),
      (false, 'order-close-rest', 'close-rest-confirm', '4'),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      final orders = FakeCustomerOrderRepository(clock: () => kTestNow);
      await pumpApp(
        tester,
        const CustomerOrderScreen(orderId: 'order-1'),
        overrides: [
          ...standardTestOverrides(),
          enabledFeaturesProvider.overrideWith(
            (ref) async => {
              WorkspaceFeature.salesOrders,
              WorkspaceFeature.billingCustomers,
              WorkspaceFeature.interWorkspaceOrders,
            },
          ),
          customerOrderRepositoryProvider.overrideWithValue(orders),
          billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
          billingCustomersReadableProvider.overrideWithValue(true),
          counterpartRepositoryProvider.overrideWithValue(_Server(stands: stands, kind: CounterpartKind.salesOrder)),
          billingPartyLinksProvider.overrideWith((ref, workspaceId) async => const []),
          myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices}),
        ],
      );
      await _settle(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      final workspaceId = container.read(currentWorkspaceProvider).value!.id;
      orders.seedConfirmed(
        workspaceId,
        subjectId: 'c-1',
        lines: const [
          StandaloneLine(
            description: 'Mats',
            quantity: '10',
            unitCode: 'piece',
            unitLabel: 'Piece',
            unEceCode: 'C62',
            unitPrice: '10',
            supply: 'goods',
            itemId: 'item-mats',
          ),
        ],
        orderedOn: kTestNow,
      );
      if (delivered != null) {
        final line = orders.linesInForce(workspaceId, 'order-1').single.lineId!;
        orders.deliveredOf = (_, _) => {line: ExactQuantity.parse(delivered)};
      }
      container.invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')));
      await _settle(tester);
      await _press(tester, _key('order-more'));
      await _press(tester, _key(action));
      expect(_key(confirm), findsOneWidget, reason: action);
      expect(_key('counterpart-reason-shown'), stands ? findsOneWidget : findsNothing, reason: '$action, $stands');
    }
  });

  testWidgets('a change is asked where the order can still take one, by whoever orders', (tester) async {
    Future<Finder> shown({
      _Server? server,
      PurchaseOrderState state = PurchaseOrderState.sent,
      Set<WorkspacePermission> may = const {WorkspacePermission.managePurchases},
    }) async {
      await _open(tester, server ?? _Server(), order: _order(state: state), may: may);
      return _wish;
    }

    expect(await shown(), findsOneWidget);
    expect(await shown(state: PurchaseOrderState.partlyReceived), findsOneWidget);
    for (final state in [
      PurchaseOrderState.received,
      PurchaseOrderState.closed,
      PurchaseOrderState.cancelled,
      PurchaseOrderState.unknown,
    ]) {
      expect(await shown(state: state), findsNothing, reason: state.name);
    }
    expect(await shown(server: _Server(stands: false)), findsNothing, reason: 'the link ended');
    expect(await shown(may: const {WorkspacePermission.issueInvoices}), findsNothing);
  });

  testWidgets('the form that cancels a linked order says who reads the reason', (tester) async {
    for (final stands in [true, false]) {
      await _open(tester, _Server(stands: stands));
      await _press(tester, _key('purchase-order-cancel-2026-0004'));
      expect(_key('purchase-order-cancel-confirm'), findsOneWidget);
      expect(_key('counterpart-reason-shown'), stands ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('the form that closes the rest of a linked order says who reads the reason', (tester) async {
    for (final stands in [true, false]) {
      await _open(tester, _Server(stands: stands), order: _order(state: PurchaseOrderState.partlyReceived, arrived: '4'));
      await _press(tester, _key('purchase-order-close-rest-2026-0004'));
      expect(_key('close-rest-confirm'), findsOneWidget);
      expect(_key('counterpart-reason-shown'), stands ? findsOneWidget : findsNothing);
    }
  });
}
