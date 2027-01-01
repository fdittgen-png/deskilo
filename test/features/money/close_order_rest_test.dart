// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rest of an order that never comes: closed with a reason, on the page of a purchase order and of a sales order.
// The order then says how much came of it, on its page and in the list, and nothing of it is awaited any more. What
// the server refuses, the Demo refuses too, and the form ([showCloseRestSheet]) tells it in words.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/orders/close_rest_sheet.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/purchase_orders_app.dart';

final _en = AppLocalizationsEn();
final _today = DateTime(2026, 11, 21);
const _phone = Size(390, 2400);
const _desk = Size(1440, 2400);
ExactQuantity _q(int count) => ExactQuantity.parse('$count');

// --- the purchase order ---

const _workspace = Workspace(
  id: 'ws',
  name: 'Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

/// A sent order of eight filters to Alpha, of which [received] arrived.
Future<(FakePurchaseOrderRepository, FakeSupplierRepository)> _purchase({int received = 6}) async {
  final suppliers = FakeSupplierRepository();
  final alpha = await suppliers.save('ws', const SupplierDraft(name: 'Alpha'));
  final repo = FakePurchaseOrderRepository(
    suppliers: () => suppliers.suppliers,
    services: () => const [],
    now: () => _today,
  );
  final o = await repo.save(
    'ws',
    'seed',
    PurchaseOrderDraft(
      supplierId: alpha,
      lines: const [PurchaseOrderLineDraft(description: 'Filters', quantity: 8, unitPriceCents: 25)],
    ),
  );
  await repo.markSent('ws', o.id, o.revision, 'sent');
  if (received > 0) await _receive(repo, received);
  return (repo, suppliers);
}

/// [count] of the filters arrive.
Future<void> _receive(FakePurchaseOrderRepository repo, int count) => repo.recordReceipt(
  'ws',
  'receipt-$count',
  PurchaseOrderReceiptDraft(
    order: repo.orders.single,
    receivedOn: _today,
    quantities: {repo.orders.single.lines.single.lineNo: _q(count)},
  ),
);

/// The refusal that closing the only order of [repo] meets.
Future<PostgrestException> _purchaseRefusal(
  FakePurchaseOrderRepository repo, {
  String reason = 'Discontinued',
  int? revision,
}) async {
  final o = repo.orders.single;
  try {
    await repo.closeRest('ws', o.id, revision ?? o.revision, reason, 'refused');
  } on PostgrestException catch (e) {
    return e;
  }
  fail('the closing was not refused');
}

/// Opens the purchase orders at [size] and the order of [repo].
Future<void> _openPurchase(
  WidgetTester tester,
  FakePurchaseOrderRepository repo,
  FakeSupplierRepository suppliers,
  Size size, {
  Set<WorkspacePermission> rights = const {WorkspacePermission.managePurchases, WorkspacePermission.viewFinances},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    purchaseOrdersApp([
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      myMemberProvider.overrideWith((ref) async => null),
      myPermissionsProvider.overrideWithValue(rights),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(repo),
      servicesProvider.overrideWith((ref) async => const <ServiceItem>[]),
      clockProvider.overrideWithValue(FixedClock(_today)), realClockProvider.overrideWithValue(FixedClock(_today)),
    ]),
  );
  await tester.pumpAndSettle();
  await openOrder(tester, repo.orders.single.reference);
  await tester.pumpAndSettle();
}

// --- the sales order ---

const _ws = 'ws-1';

/// Eight filters at 10.00 each.
const _filters = StandaloneLine(
  description: 'Filters',
  quantity: '8',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: 'goods',
  itemId: 'item-filters',
);

/// The confirmed order-1 of eight filters, of which [delivered] left.
FakeCustomerOrderRepository _sales({int delivered = 6}) {
  final orders = FakeCustomerOrderRepository(clock: () => _today)
    ..seedConfirmed(_ws, subjectId: 'c-1', lines: const [_filters], orderedOn: _today);
  final line = orders.linesInForce(_ws, 'order-1').single.lineId!;
  orders.deliveredOf = (_, _) => {if (delivered > 0) line: _q(delivered)};
  return orders;
}

/// Closes the rest of order-1 as the page does.
Future<void> _closeSales(
  FakeCustomerOrderRepository orders, {
  int revision = 1,
  String reason = 'Discontinued',
  String requestId = 'r1',
}) => orders.closeRest(_ws, 'order-1', revision: revision, reason: reason, requestId: requestId);

/// A refusal of [kind] that names [words].
Matcher _refuses(OrderRefusalKind kind, [List<String>? words]) => throwsA(
  isA<OrderRefusal>()
      .having((r) => r.kind, 'kind', kind)
      .having((r) => r.missing, 'words', words ?? anything),
);

/// Opens order-1, or the list of orders, at [size].
Future<void> _openSales(WidgetTester tester, FakeCustomerOrderRepository orders, Size size, {bool list = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // a page opened after another starts over, with its own providers
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => list ? const CustomerOrdersScreen() : const CustomerOrderScreen(orderId: 'order-1'),
        ),
        GoRoute(path: '/money/orders', builder: (_, _) => const Text('list-page')),
        GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('detail-${s.pathParameters['id']}')),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(
        FakeBillingCustomerRepository()
          ..seed(
            _ws,
            const BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi')),
          ),
      ),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in WorkspaceFeature.values)
          if (f != WorkspaceFeature.recordingPrivacy) f,
      }),
    ],
  );
  await tester.pumpAndSettle();
}

/// Scrolls to [key] and taps it.
Future<void> _tap(WidgetTester tester, Key key) async {
  final target = find.byKey(key).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Writes [reason] into the form and confirms it.
Future<void> _confirm(WidgetTester tester, String reason) async {
  final field = find.byKey(const ValueKey('close-rest-reason'));
  await tester.enterText(find.descendant(of: field, matching: find.byType(EditableText), matchRoot: true), reason);
  await tester.pumpAndSettle();
  await _tap(tester, const ValueKey('close-rest-confirm'));
}

void main() {
  group('what the server answers', () {
    test('a partly received purchase order with a closing day reads as closed', () {
      final order = PurchaseOrder.fromJson(const {
        'id': 'o-1',
        'reference': '2026-0001',
        'supplier_id': 's-1',
        'supplier_name': 'Alpha',
        'state': 'partly_received',
        'closed_at': '2026-11-21T10:00:00Z',
        'close_reason': 'Discontinued',
        'currency': 'EUR',
        'revision': 4,
        'lines': <Object?>[],
      });
      expect((order.state, order.closeReason, order.restClosable), (PurchaseOrderState.closed, 'Discontinued', false));
      expect(order.state.open, isFalse, reason: 'nothing more is expected');
    });

    test('a refusal of a purchase order gives its words, and one it does not know gives none', () {
      PostgrestException refused(String code, [String? details]) =>
          PostgrestException(message: 'no', code: code, details: details);
      expect(
        purchaseRestRefusal(_en, refused(DkCode.dkg32, '{"reason": "nothing_left"}')),
        _en.orderRestRefusedNothingLeft,
      );
      expect(purchaseRestRefusal(_en, refused(PgCode.serializationFailure)), _en.orderRestStale);
      expect(purchaseRestRefusal(_en, refused(DkCode.dkg32, 'later')), isNull);
      expect(purchaseRestRefusal(_en, refused(DkCode.dkg32, '{"reason": "later"}')), isNull);
    });

    test('a closed sales order says what was delivered of what was ordered, without one unit only that it is closed', () {
      final counted = OrderClosedRest.fromJson(
        JsonReader.of(const {'reason': 'Gone', 'ordered': '8', 'delivered': '6'}, context: 'closed'),
      );
      expect(salesRestClosedText(_en, AppFormat.fallback, counted?.count), _en.orderRestClosedDelivered('6', '8'));
      final mixed = OrderClosedRest.fromJson(
        JsonReader.of(const {'reason': 'Gone', 'ordered': null, 'delivered': null}, context: 'closed'),
      );
      expect((mixed?.reason, salesRestClosedText(_en, AppFormat.fallback, mixed?.count)), ('Gone', _en.orderRestClosed));
    });
  });

  group('the Demo closes a purchase order', () {
    test('6 of 8 received: closed once per request, and nothing more is received or cancelled', () async {
      final (repo, _) = await _purchase();
      final before = repo.orders.single;
      final closed = await repo.closeRest('ws', before.id, before.revision, ' Discontinued ', 'close');
      expect((closed.state, closed.closeReason), (PurchaseOrderState.closed, 'Discontinued'));
      expect(closed.receivedCount, (done: _q(6), ordered: _q(8)));
      expect(closed.lines.single.receivedQuantity, _q(6), reason: 'what came stays');

      final again = await repo.closeRest('ws', before.id, before.revision, 'Discontinued', 'close');
      expect(again.revision, closed.revision, reason: 'the same request does nothing twice');
      expect((await _purchaseRefusal(repo)).details, contains(RestRefusalWords.closed));
      await expectLater(
        _receive(repo, 2),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkg32)),
      );
      await expectLater(
        repo.cancel('ws', closed.id, closed.revision, 'Changed', 'cancel'),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkg32)),
      );
    });

    test('refused without a reason, with nothing or everything received, cancelled, or on a stale revision', () async {
      final (partly, _) = await _purchase();
      expect((await _purchaseRefusal(partly, reason: '  ')).details, contains(RestRefusalWords.noReason));
      expect((await _purchaseRefusal(partly, revision: 1)).code, PgCode.serializationFailure);
      final (nothing, _) = await _purchase(received: 0);
      expect((await _purchaseRefusal(nothing)).details, contains(RestRefusalWords.nothingReceived));
      final o = nothing.orders.single;
      await nothing.cancel('ws', o.id, o.revision, 'Changed', 'cancel');
      expect((await _purchaseRefusal(nothing)).details, contains(RestRefusalWords.cancelled));
      final (whole, _) = await _purchase(received: 8);
      expect((await _purchaseRefusal(whole)).details, contains(RestRefusalWords.nothingLeft));
    });
  });

  group('the Demo closes a sales order', () {
    test('6 of 8 delivered: the order holds six, the backlog is empty and the invoice takes six', () async {
      final orders = _sales();
      expect(await orders.backlog(_ws), hasLength(1));
      await _closeSales(orders);
      final order = await orders.orderById(_ws, 'order-1');
      expect((order.closed?.reason, order.closed?.count), ('Discontinued', (done: _q(6), ordered: _q(8))));
      expect(order.shown?.totals?.totalCents, 7200, reason: 'six at 10.00 and the tax');
      expect(await orders.backlog(_ws), isEmpty);
      expect(order.restClosable, isFalse);

      await _closeSales(orders);
      expect((await orders.orderById(_ws, 'order-1')).current?.revision, order.current?.revision, reason: 'closed once');
      await expectLater(
        _closeSales(orders, revision: 2, requestId: 'r2'),
        _refuses(OrderRefusalKind.restKept, [RestRefusalWords.closed]),
      );
      await expectLater(orders.amend(_ws, 'order-1'), _refuses(OrderRefusalKind.restKept));
    });

    test('refused without a reason, with nothing or everything delivered, stale, or paid above what left', () async {
      await expectLater(_closeSales(_sales(), reason: ' '), _refuses(OrderRefusalKind.incomplete, ['reason']));
      await expectLater(_closeSales(_sales(), revision: 7), _refuses(OrderRefusalKind.stale));
      await expectLater(
        _closeSales(_sales(delivered: 0)),
        _refuses(OrderRefusalKind.restKept, [RestRefusalWords.nothingDelivered]),
      );
      await expectLater(
        _closeSales(_sales(delivered: 8)),
        _refuses(OrderRefusalKind.restKept, [RestRefusalWords.nothingLeft]),
      );
      final paid = _sales();
      await paid.recordPayment(
        _ws,
        'order-1',
        input: OrderPaymentInput(amountMinor: 8200, method: PaymentMethod.bankTransfer, paidOn: _today),
        requestId: 'p1',
      );
      await expectLater(_closeSales(paid), _refuses(OrderRefusalKind.restKept, [RestRefusalWords.advance, '1000']));
      expect((await paid.orderById(_ws, 'order-1')).closed, isNull, reason: 'a refusal closes nothing');
    });

    test('an invoiced order keeps its rest', () async {
      final orders = _sales();
      await orders.invoice(_ws, 'order-1', draftRevision: 1, requestId: 'i1');
      await expectLater(_closeSales(orders), _refuses(OrderRefusalKind.restKept, [RestRefusalWords.invoiced]));
    });
  });

  for (final size in [_phone, _desk]) {
    final width = size.width.toInt();
    testWidgets('at $width px the rest of a purchase order is closed with a reason, and the order says it', (tester) async {
      final (repo, suppliers) = await _purchase();
      final reference = repo.orders.single.reference;
      await _openPurchase(tester, repo, suppliers, size);
      await _tap(tester, ValueKey('purchase-order-close-rest-$reference'));
      expect(find.text(_en.orderRestHintPurchase), findsOneWidget);
      await _confirm(tester, 'Discontinued');
      expect(repo.orders.single.state, PurchaseOrderState.closed);
      expect(find.byKey(const ValueKey('close-rest-reason')), findsNothing, reason: 'the form is gone');
      expect(find.text(_en.orderRestClosedReceived('6', '8')), findsWidgets);
      expect(find.text(_en.orderRestClosedBecause('Discontinued')), findsOneWidget);
      expect(find.byKey(ValueKey('purchase-order-close-rest-$reference')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width px a purchase order that another person closed is refused in words', (tester) async {
      final (repo, suppliers) = await _purchase();
      final o = repo.orders.single;
      await _openPurchase(tester, repo, suppliers, size);
      await _tap(tester, ValueKey('purchase-order-close-rest-${o.reference}'));
      await repo.closeRest('ws', o.id, o.revision, 'Elsewhere', 'other');
      await _confirm(tester, 'Discontinued');
      expect(find.text(_en.orderRestRefusedClosed), findsWidgets);
      expect(repo.orders.single.closeReason, 'Elsewhere');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width px a sales order of which no delivery counts any more can be cancelled', (tester) async {
      await _openSales(tester, _sales(delivered: 0), size);
      await _tap(tester, const ValueKey('order-more'));
      expect(find.byKey(const ValueKey('order-cancel')), findsOneWidget);
    });
    testWidgets('at $width px the rest of a sales order is closed with a reason, and page and list say it', (tester) async {
      final orders = _sales();
      await _openSales(tester, orders, size);
      await _tap(tester, const ValueKey('order-more'));
      expect(find.byKey(const ValueKey('order-cancel')), findsNothing, reason: 'something of a delivery still counts');
      await _tap(tester, const ValueKey('order-close-rest'));
      expect(find.text(_en.orderRestHintSales), findsOneWidget);
      await _confirm(tester, 'Discontinued');
      expect((await orders.orderById(_ws, 'order-1')).closed?.reason, 'Discontinued');
      expect(find.text(_en.orderRestClosedDelivered('6', '8')), findsWidgets);
      expect(find.byKey(const ValueKey('order-closed-reason')), findsOneWidget);
      // neither changed nor cancelled afterwards: the server would refuse both
      if (find.byKey(const ValueKey('order-more')).evaluate().isNotEmpty) await _tap(tester, const ValueKey('order-more'));
      expect(find.byKey(const ValueKey('order-amend')), findsNothing);
      expect(find.byKey(const ValueKey('order-cancel')), findsNothing);
      expect(tester.takeException(), isNull);

      await _openSales(tester, orders, size, list: true);
      // in the table the state is one word, and the sentence stands on the card
      final closed = find.byKey(const ValueKey('records-rows')).evaluate().isEmpty
          ? find.textContaining(_en.orderRestClosedDelivered('6', '8'))
          : find.widgetWithText(StatusChip, _en.orderRestClosed);
      expect(closed, findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width px a payment above the delivered goods is named in the refusal', (tester) async {
      final orders = _sales();
      await orders.recordPayment(
        _ws,
        'order-1',
        input: OrderPaymentInput(amountMinor: 8200, method: PaymentMethod.bankTransfer, paidOn: _today),
        requestId: 'p1',
      );
      await _openSales(tester, orders, size);
      await _tap(tester, const ValueKey('order-more'));
      await _tap(tester, const ValueKey('order-close-rest'));
      await _confirm(tester, 'Discontinued');
      expect(find.textContaining('10.00'), findsWidgets);
      expect(find.byKey(const ValueKey('close-rest-reason')), findsOneWidget, reason: 'the form stays open');
      expect((await orders.orderById(_ws, 'order-1')).closed, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  /// The confirmation of the form; its press does nothing while it waits.
  VoidCallback? confirmation(WidgetTester tester) => tester
      .widget<ButtonStyleButton>(
        find.descendant(
          of: find.byKey(const ValueKey('close-rest-confirm')),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          matchRoot: true,
        ),
      )
      .onPressed;

  testWidgets('the form shows the totals before the person confirms, and closes nothing when goods left meanwhile', (tester) async {
    final orders = _sales();
    await _openSales(tester, orders, const Size(390, 844));
    await _tap(tester, const ValueKey('order-more'));
    await _tap(tester, const ValueKey('order-close-rest'));
    expect(find.text(_en.orderRestTotalNow('€96.00')), findsOneWidget);
    expect(find.text(_en.orderRestTotalAfter('€72.00')), findsOneWidget);

    // a seventh filter leaves, on another device
    final line = orders.linesInForce(_ws, 'order-1').single.lineId!;
    orders.deliveredOf = (_, _) => {line: _q(7)};
    await _confirm(tester, 'Discontinued');
    expect(find.text(_en.orderRestTotalChanged), findsOneWidget);
    expect((await orders.orderById(_ws, 'order-1')).closed, isNull);
    expect(find.text(_en.orderRestTotalAfter('€84.00')), findsOneWidget, reason: 'read again');
    expect(find.text('Discontinued'), findsOneWidget, reason: 'what was typed stays');

    await _tap(tester, const ValueKey('close-rest-confirm'));
    final closed = await orders.orderById(_ws, 'order-1');
    expect(closed.closed?.reason, 'Discontinued');
    expect(closed.closed?.count?.done, _q(7));
    expect(tester.takeException(), isNull);
  });

  testWidgets('without the totals the confirmation waits, and they are read again on request', (tester) async {
    final orders = _sales();
    await _openSales(tester, orders, const Size(390, 844));
    await _tap(tester, const ValueKey('order-more'));
    orders.failNext = StateError('no connection');
    await _tap(tester, const ValueKey('order-close-rest'));
    expect(find.byKey(const ValueKey('close-rest-total-after')), findsNothing);
    expect(confirmation(tester), isNull);
    await _tap(tester, const ValueKey('close-rest-total-retry'));
    expect(find.byKey(const ValueKey('close-rest-total-after')), findsOneWidget);
    expect(confirmation(tester), isNotNull);
  });

  testWidgets('the action is not offered where nothing came, nor without the right to write', (tester) async {
    final (nothing, suppliers) = await _purchase(received: 0);
    await _openPurchase(tester, nothing, suppliers, _desk);
    expect(find.byKey(ValueKey('purchase-order-close-rest-${nothing.orders.single.reference}')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    final (partly, others) = await _purchase();
    await _openPurchase(tester, partly, others, _desk, rights: const {WorkspacePermission.viewFinances});
    expect(find.byKey(ValueKey('purchase-order-close-rest-${partly.orders.single.reference}')), findsNothing);

    await _openSales(tester, _sales(delivered: 0), _desk);
    await _tap(tester, const ValueKey('order-more'));
    expect(find.byKey(const ValueKey('order-close-rest')), findsNothing);
  });
}
