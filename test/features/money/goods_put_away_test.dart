// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4171 (B) -- putting a delivery away into stock on the order's own pane, as a
// buyer who also manages the stock uses it: a partial delivery recorded and put
// away in one go, what remains put away later in parts, never more than arrived
// (said under the field), a line that is not stock named and not dropped, and
// nothing offered to a buyer who does not manage the stock. The Demo's receiving
// answers by the server's rules (pgTAP 490).
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/purchase_order_stock_seam.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_record.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo/features/stock/presentation/order_goods.dart';
import 'package:deskilo/features/stock/presentation/purchase_order_stock_seam_impl.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, JsonShapeException;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/purchase_orders_app.dart';

final _en = AppLocalizationsEn();
final _today = DateTime(2026, 11, 4);

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

/// A sent order to Alpha: 40 kg of the shop's coffee beans (a stock item) and a
/// line of paper towels (free text, not stock).
Future<(FakePurchaseOrderRepository, FakeSupplierRepository)> _orders([List<PurchaseOrderLineDraft>? lines, FakePurchaseOrderRepository Function(FakeSupplierRepository suppliers)? make]) async {
  final suppliers = FakeSupplierRepository();
  final alpha = await suppliers.save('ws-1', const SupplierDraft(name: 'Alpha'));
  final repo = make?.call(suppliers) ??
      FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => _today);
  final o = await repo.save(
    'ws-1',
    'seed',
    PurchaseOrderDraft(
      supplierId: alpha,
      lines: lines ?? const [
        PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Coffee beans', quantity: 40, unit: 'kg', unitPriceCents: 900),
        PurchaseOrderLineDraft(description: 'Paper towels', quantity: 12, unit: 'roll', unitPriceCents: 150),
      ],
    ),
  );
  await repo.markSent('ws-1', o.id, o.revision, 'sent');
  return (repo, suppliers);
}

class _World {
  _World(this.repo, this.suppliers, this.config, this.receiving, this.ledger);

  final FakePurchaseOrderRepository repo;
  final FakeSupplierRepository suppliers;
  final DemoStockConfigCommands config;
  final DemoStockReceivingCommands receiving;
  final DemoStockLedger ledger;
}

Future<_World> _world([List<PurchaseOrderLineDraft>? lines, FakePurchaseOrderRepository Function(FakeSupplierRepository suppliers)? make]) async {
  final (repo, suppliers) = await _orders(lines, make);
  final config = DemoStockConfigCommands('ws-1');
  config.homePlaces['demo-item-beans'] = 'demo-place-main';
  final ledger = DemoStockLedger('ws-1', config);
  return _World(repo, suppliers, config, DemoStockReceivingCommands('ws-1', repo, config, ledger), ledger);
}

Widget _app(_World w, Set<WorkspacePermission> rights, {StockReceivingCommands? receiving}) => purchaseOrdersApp([
  currentWorkspaceProvider.overrideWith((ref) async => _workspace),
  myMemberProvider.overrideWith((ref) async => null),
  myPermissionsProvider.overrideWithValue(rights),
  enabledFeaturesSyncProvider.overrideWithValue({
    WorkspaceFeature.purchases,
    WorkspaceFeature.purchaseOrders,
    WorkspaceFeature.stockManagement,
    WorkspaceFeature.stockReceiving,
  }),
  supplierRepositoryProvider.overrideWithValue(w.suppliers),
  purchaseOrderRepositoryProvider.overrideWithValue(w.repo),
  // what the composition root wires: the stock's own part of the order pane
  purchaseOrderStockSeamProvider.overrideWithValue(const StockPurchaseOrderSeam()),
  stockQueriesProvider.overrideWithValue(DemoStockQueries(w.ledger)),
  stockConfigCommandsProvider.overrideWithValue(w.config),
  stockReceivingCommandsProvider.overrideWithValue(receiving ?? w.receiving),
  servicesProvider.overrideWith((ref) async => const <ServiceItem>[]),
  clockProvider.overrideWithValue(FixedClock(_today)), realClockProvider.overrideWithValue(FixedClock(_today)),
]);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

const _buyer = {WorkspacePermission.managePurchases, WorkspacePermission.manageStock};

Future<void> _open(WidgetTester tester, _World w, Size size, Set<WorkspacePermission> rights) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(w, rights));
  await _settle(tester);
  await openOrder(tester, '2026-0001');
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// The answer of a server that was too slow and undid what it was asked.
const _stopped = PostgrestException(message: 'canceling statement due to statement timeout', code: PgCode.queryCanceled);

/// #5227 -- what the form sends to the stock, kept to be read.
class _Spy extends DemoStockReceivingCommands {
  _Spy(_World w) : super('ws-1', w.repo, w.config, w.ledger);

  final sent = <PutAwayAllocation>[];

  @override
  Future<PutAwayResult> recordAndPutAway(String workspaceId, DeliveryDraft delivery, List<PutAwayAllocation> allocations, String requestId) {
    sent.addAll(allocations);
    return super.recordAndPutAway(workspaceId, delivery, allocations, requestId);
  }
}

/// Receiving whose server saves and whose first answer cannot be read; the request ids it was asked under.
class _Unreadable extends DemoStockReceivingCommands {
  _Unreadable(_World w) : super('ws-1', w.repo, w.config, w.ledger);

  final requests = <String>[];

  /// Whether the server stops what it is asked next.
  bool stops = false;

  /// What [write] answered, lost the first time it is asked.
  Future<PutAwayResult> _lostOnce(String requestId, Future<PutAwayResult> Function() write) async {
    requests.add(requestId);
    if (stops) throw _stopped;
    final answer = await write();
    if (requests.length == 1) throw const JsonShapeException('answer', 'entered_quantity', 'String', 'int');
    return answer;
  }

  @override
  Future<PutAwayResult> recordAndPutAway(String workspaceId, DeliveryDraft delivery, List<PutAwayAllocation> allocations, String requestId) =>
      _lostOnce(requestId, () => super.recordAndPutAway(workspaceId, delivery, allocations, requestId));

  @override
  Future<PutAwayResult> putAway(String workspaceId, String receiptId, List<PutAwayAllocation> allocations, String requestId) =>
      _lostOnce(requestId, () => super.putAway(workspaceId, receiptId, allocations, requestId));
}

/// Orders whose server records a delivery and whose first answer is lost, or, when it [refuses], records none.
class _LostAnswer extends FakePurchaseOrderRepository {
  _LostAnswer(FakeSupplierRepository suppliers, {this.refuses = false})
    : super(suppliers: () => suppliers.suppliers, services: () => const [], now: () => _today);

  final bool refuses;

  /// Whether the server stops what it is asked next.
  bool stops = false;

  /// The request ids a delivery was sent under.
  final requests = <String>[];

  @override
  Future<PurchaseOrder> recordReceipt(String workspaceId, String requestId, PurchaseOrderReceiptDraft draft) async {
    if (refuses) throw const PostgrestException(message: 'stale revision', code: PgCode.serializationFailure);
    requests.add(requestId);
    if (stops) throw _stopped;
    final order = await super.recordReceipt(workspaceId, requestId, draft);
    if (requests.length == 1) throw const JsonShapeException('answer', 'received_quantity', 'String', 'int');
    return order;
  }
}

/// Receiving whose list of what is put away cannot be read while [broken].
class _BrokenRead extends DemoStockReceivingCommands {
  _BrokenRead(_World w) : super('ws-1', w.repo, w.config, w.ledger);

  bool broken = true;

  @override
  Future<List<ReceiptAllocation>> allocationsOfOrder(String workspaceId, String orderId) async {
    if (broken) throw StateError('unread');
    return super.allocationsOfOrder(workspaceId, orderId);
  }
}

/// Beans that arrived as two boxes and are kept by the kilo.
class _InBoxes extends DemoStockReceivingCommands {
  _InBoxes(_World w) : super('ws-1', w.repo, w.config, w.ledger);

  @override
  Future<List<ReceiptAllocation>> allocationsOfOrder(String workspaceId, String orderId) async => [
    ReceiptAllocation(
      id: 'a',
      receiptLineId: 'l',
      itemId: 'demo-item-beans',
      variantId: null,
      lotId: 'lot',
      locationId: 'place',
      movementId: 'm',
      enteredQuantity: ExactQuantity.parse('2'),
      inventoryQuantity: ExactQuantity.parse('12'),
      lineNo: 1,
      enteredUnit: 'box',
    ),
  ];
}

Future<void> _openWith(WidgetTester tester, _World w, Size size, StockReceivingCommands receiving) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(w, _buyer, receiving: receiving));
  await _settle(tester);
  await openOrder(tester, '2026-0001');
  await _settle(tester);
}

/// What the page says of line [line] of the order, [text] by itself.
Finder _ofLine(int line, String text) =>
    find.descendant(of: find.byKey(ValueKey('purchase-order-line-2026-0001-$line')), matching: find.text(text));

/// The quantity in stock of line [line], when it reads [text].
Finder _inStock(int line, String text) =>
    find.descendant(of: find.byKey(ValueKey('purchase-order-goods-2026-0001-$line')), matching: find.text(text));

void main() {
  testWidgets('on a page of its own the lines are one table: each heading once, the goods in stock in their row', (tester) async {
    final w = await _world();
    await _open(tester, w, const Size(900, 1400), _buyer);
    await _tap(tester, 'purchase-order-receive-2026-0001');
    await _tap(tester, 'purchase-order-receive-confirm');
    for (final heading in [
      _en.expenseSupplyItem,
      _en.purchaseOrderColumnOrdered,
      _en.purchaseOrderColumnReceived,
      _en.purchaseOrderReceiveRejected,
      _en.purchaseOrderColumnInStock,
      _en.purchaseOrderColumnPriceWithTax,
      _en.purchasesGross,
    ]) {
      final lines = find.byKey(const ValueKey('purchase-order-lines-2026-0001'));
      expect(find.descendant(of: lines, matching: find.text(heading)), findsOneWidget, reason: heading);
    }
    expect(_inStock(1, '40 kg'), findsOneWidget);
    expect(_ofLine(2, '–'), findsOneWidget, reason: 'paper towels are not stock');
    expect(tester.takeException(), isNull);
  });

  for (final (name, size) in [('phone', const Size(390, 2400)), ('desk', const Size(1440, 2400))]) {
    group('on a $name', () {
      testWidgets('a partial delivery is recorded and put away in one go; the free-text line is named, not dropped', (tester) async {
        final w = await _world();
        await _open(tester, w, size, _buyer);
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-different');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), '20');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-2')), '');
        expect(find.byKey(const ValueKey('putaway-2-not-stock')), findsOneWidget, reason: 'paper towels are not stock: named');
        await _tap(tester, 'purchase-order-receive-confirm');
        final receipt = w.repo.receipts.single;
        expect(receipt.lines, {1: ExactQuantity.parse('20')}, reason: 'the delivery was recorded');
        final rows = await w.receiving.allocationsOfOrder('ws-1', w.repo.orders.single.id);
        expect(rows.map((a) => (a.lineNo, a.enteredQuantity.text, a.enteredUnit)), [(1, '20', 'kg')]);
        expect(_ofLine(1, '40 kg'), findsOneWidget, reason: 'ordered');
        expect(_ofLine(1, '20 kg'), findsNWidgets(2), reason: 'received and in stock stand side by side');
        expect(_inStock(1, '20 kg'), findsOneWidget);
        expect(find.byKey(const ValueKey('purchase-order-goods-2026-0001-2')), findsNothing, reason: 'paper towels are not stock');
        expect(find.text('Coffee beans'), findsOneWidget, reason: 'each item stands on the page once');
      });

      testWidgets('after 6, 2 and 12 put away the page says so and offers no put-away', (tester) async {
        final w = await _world(const [
          PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Espresso', quantity: 6, unit: 'kg', unitPriceCents: 900),
          PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Decaf', quantity: 2, unit: 'kg', unitPriceCents: 950),
          PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Filter', quantity: 12, unit: 'kg', unitPriceCents: 800),
        ]);
        await _open(tester, w, size, _buyer);
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-confirm');
        for (final (line, quantity) in [(1, '6 kg'), (2, '2 kg'), (3, '12 kg')]) {
          expect(_inStock(line, quantity), findsOneWidget);
        }
        expect(find.text(_en.stockOrderNothingInStock), findsNothing);
        expect(find.textContaining(_en.stockPutAwayRemainingOf('')), findsNothing, reason: 'nothing is left to put away');
      });

      testWidgets('a failed read of what is put away says so with "Try again", and offers no put-away until it is read', (tester) async {
        final w = await _world();
        final receiving = _BrokenRead(w);
        await _openWith(tester, w, size, receiving);
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-different');
        await _tap(tester, 'purchase-order-receive-also');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), '20');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-2')), '');
        await _tap(tester, 'purchase-order-receive-confirm');
        final id = w.repo.receipts.single.id;
        expect(find.byKey(const ValueKey('purchase-order-putaway-failed')), findsOneWidget);
        expect(find.byKey(ValueKey('purchase-order-putaway-2026-0001-$id')), findsNothing);
        expect(find.text(_en.stockOrderNothingInStock), findsNothing, reason: 'an unread list is not "nothing"');
        expect(find.text(_en.purchaseOrderColumnInStock), findsNothing, reason: 'no figure is claimed for it');
        receiving.broken = false;
        await _tap(tester, 'purchase-order-putaway-retry');
        expect(find.byKey(const ValueKey('purchase-order-putaway-failed')), findsNothing);
        expect(find.byKey(ValueKey('purchase-order-putaway-2026-0001-$id')), findsOneWidget);
      });

      testWidgets('a delivery whose answer cannot be read may be saved: "Check" reads the order, the request id stays', (tester) async {
        final w = await _world();
        final receiving = _Unreadable(w);
        await _openWith(tester, w, size, receiving);
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-different');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), '20');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-2')), '');
        expect(find.byKey(const ValueKey('putaway-check')), findsNothing);
        await _tap(tester, 'purchase-order-receive-confirm');
        expect(find.text(_en.stockPutAwayMayBeSaved), findsOneWidget);
        expect(find.textContaining(_en.failureNothingSaved), findsNothing);
        await _tap(tester, 'putaway-check');
        final id = w.repo.receipts.single.id;
        expect(tester.widget<Text>(find.byKey(const ValueKey('putaway-check-received-1'))).data, 'Coffee beans: 20 kg of 40 kg received');
        expect(find.byKey(ValueKey('putaway-check-2026-0001-$id-1')), findsOneWidget, reason: 'the delivery is there, put away');
        await _tap(tester, 'purchase-order-receive-confirm');
        expect(find.byKey(const ValueKey('purchase-order-receive-confirm')), findsNothing, reason: 'the repeated request is answered');
        expect(receiving.requests.toSet(), hasLength(1));
        expect(w.repo.receipts, hasLength(1), reason: 'recorded once');
        expect(_inStock(1, '20 kg'), findsOneWidget);
      });

      // the sheet of showPutAwaySheet, which has its own form
      testWidgets('a put-away of what remains whose answer cannot be read offers the same check', (tester) async {
        final w = await _world();
        final receiving = _Unreadable(w);
        await _openWith(tester, w, size, receiving);
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-different');
        await _tap(tester, 'purchase-order-receive-also');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), '20');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-2')), '');
        await _tap(tester, 'purchase-order-receive-confirm');
        final id = w.repo.receipts.single.id;
        await _tap(tester, 'purchase-order-putaway-2026-0001-$id');
        await _tap(tester, 'putaway-confirm');
        expect(find.text(_en.stockPutAwayMayBeSaved), findsOneWidget);
        await _tap(tester, 'putaway-check');
        expect(tester.widget<Text>(find.byKey(ValueKey('putaway-check-2026-0001-$id-1'))).data, _en.stockPutAwayProgress('Coffee beans', '20 kg', '0 kg'));
      });

      testWidgets('what remains is put away later, in parts, and never more than arrived', (tester) async {
        final w = await _world();
        await _open(tester, w, size, _buyer);
        // the delivery alone: 20 kg, nothing put away
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-different');
        await _tap(tester, 'purchase-order-receive-also');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), '20');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-2')), '');
        await _tap(tester, 'purchase-order-receive-confirm');
        final id = w.repo.receipts.single.id;
        expect(find.text(_en.stockOrderNothingInStock), findsOneWidget);
        // 30 is more than arrived
        await _tap(tester, 'purchase-order-putaway-2026-0001-$id');
        expect(find.text(_en.stockPutAwayTitle(w.repo.orders.single.shownNumber!)), findsOneWidget, reason: 'the number the order shows');
        await tester.enterText(find.byKey(const ValueKey('putaway-1-qty')), '30');
        await _tap(tester, 'putaway-confirm');
        expect(find.text(_en.stockReasonOverAllocated), findsOneWidget, reason: 'said under the field; nothing is put away');
        expect(await w.receiving.allocationsOfOrder('ws-1', w.repo.orders.single.id), isEmpty);
        // 12, then the 8 that remain
        await tester.enterText(find.byKey(const ValueKey('putaway-1-qty')), '12');
        await _tap(tester, 'putaway-confirm');
        expect(_inStock(1, '12 kg'), findsOneWidget);
        await _tap(tester, 'purchase-order-putaway-2026-0001-$id');
        expect(tester.widget<TextField>(find.descendant(of: find.byKey(const ValueKey('putaway-1-qty')), matching: find.byType(TextField))).controller!.text, '8',
            reason: 'what is left is the default');
        await _tap(tester, 'putaway-confirm');
        expect(_inStock(1, '20 kg'), findsOneWidget, reason: 'both parts in one figure');
        expect(find.byKey(ValueKey('purchase-order-putaway-2026-0001-$id')), findsNothing, reason: 'nothing is left to put away');
        final rows = await w.receiving.allocationsOfOrder('ws-1', w.repo.orders.single.id);
        expect(rows.length, 2, reason: 'each part is its own allocation');
      });

      // #5226 -- every quantity of the delivery says its unit: what is to come, what is rejected, what arrived.
      testWidgets('goods the stock keeps in another unit than the order show both, that one in brackets', (tester) async {
        final w = await _world();
        await _openWith(tester, w, size, _InBoxes(w));
        expect(_inStock(1, '2 box (12 kg)'), findsOneWidget);
      });

      testWidgets('the movement chosen among several is the one that opens', (tester) async {
        final w = await _world();
        await _open(tester, w, size, _buyer);
        final chosen = chooseGoodsMovement(tester.element(find.byType(PurchaseOrderRecord)), {'m-1': '12 kg', 'm-2': '8 kg'});
        await _settle(tester);
        await _tap(tester, 'purchase-order-goods-m-2');
        expect(await chosen, 'm-2');
      });

      testWidgets('two deliveries still to put away name their day each; goods put away in two goes let the reader choose the movement', (tester) async {
        final w = await _world();
        await _open(tester, w, size, _buyer);
        for (final arrived in ['12', '20']) {
          await _tap(tester, 'purchase-order-receive-2026-0001');
          await _tap(tester, 'purchase-order-receive-different');
          await _tap(tester, 'purchase-order-receive-also');
          await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), arrived);
          await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-2')), '');
          await _tap(tester, 'purchase-order-receive-confirm');
        }
        expect(find.textContaining(_en.stockPutAwayRemainingOf('')), findsNWidgets(2));
        for (final delivery in w.repo.receipts.toList()) {
          await _tap(tester, 'purchase-order-putaway-2026-0001-${delivery.id}');
          await _tap(tester, 'putaway-confirm');
        }
        expect(_inStock(1, '32 kg'), findsOneWidget);
        await _tap(tester, 'purchase-order-goods-2026-0001-1');
        for (final a in await w.receiving.allocationsOfOrder('ws-1', w.repo.orders.single.id)) {
          expect(find.byKey(ValueKey('purchase-order-goods-${a.movementId}')), findsOneWidget);
        }
      });

      testWidgets('#5226 the delivery names the line\'s unit on what is to come, rejected and received', (tester) async {
        final w = await _world();
        await _open(tester, w, size, _buyer);
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-different');
        await _tap(tester, 'purchase-order-receive-also');
        expect(find.text(_en.purchaseOrderReceiveOrdered('40 kg', '40 kg')), findsOneWidget);
        expect(find.text(_en.purchaseOrderReceiveOrdered('12 roll', '12 roll')), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), '40');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-rejected-1')), '4');
        await _settle(tester);
        expect(find.text(_en.purchaseOrderReceiveAccepted('36 kg')), findsOneWidget, reason: 'arrived less rejected');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-reason-1')), 'Torn bags');
        await _tap(tester, 'purchase-order-receive-again-no-1');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-2')), '');
        await _tap(tester, 'purchase-order-receive-confirm');
        for (final quantity in ['40 kg', '36 kg', '4 kg']) {
          expect(_ofLine(1, quantity), findsWidgets, reason: 'ordered, received or rejected: $quantity');
        }
      });

      // #5227 -- a total cost is an amount of the valuation currency in the member's format, made minor units once: never
      // typed in minor units; blank is refused (not known is its own choice) and so is a third decimal of a euro.
      testWidgets('#5227 a total cost is typed as euros and sent as cents; blank and too many decimals are refused', (tester) async {
        final w = await _world();
        final spy = _Spy(w);
        await _openWith(tester, w, size, spy);
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-different');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-2')), '');
        await _tap(tester, 'putaway-1-different');
        await tester.tap(find.text(_en.stockPutAwayCostEntered));
        await _settle(tester);
        expect(find.text(_en.stockPutAwayCostTotal), findsOneWidget);
        expect(find.textContaining('minor units'), findsNothing);
        await _tap(tester, 'purchase-order-receive-confirm');
        expect(find.text(_en.amountFieldRequired), findsOneWidget, reason: 'blank is not zero and not unknown');
        await tester.enterText(find.byKey(const ValueKey('putaway-1-total')), '104.456');
        await _tap(tester, 'purchase-order-receive-confirm');
        expect(find.text(_en.amountFieldTooManyDecimals(2, 'EUR')), findsOneWidget);
        expect(spy.sent, isEmpty, reason: 'nothing is sent while a field is refused');
        await tester.enterText(find.byKey(const ValueKey('putaway-1-total')), '104.45');
        await _tap(tester, 'purchase-order-receive-confirm');
        expect(spy.sent.single.cost, isA<KnownCost>().having((c) => c.totalMinor, 'totalMinor', 10445));
      });

      testWidgets('a delivery without put-away whose answer is lost may be saved: it is checked, and sent again it is recorded once', (tester) async {
        final w = await _world(null, _LostAnswer.new);
        final orders = w.repo as _LostAnswer;
        await _open(tester, w, size, {WorkspacePermission.managePurchases});
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-confirm');
        expect(find.text(_en.stockPutAwayMayBeSaved), findsOneWidget);
        expect(find.text(_en.purchaseOrderRefused), findsNothing);
        await _tap(tester, 'purchase-order-receive-check');
        expect(find.byKey(const ValueKey('purchase-order-receive-check-received-1')), findsOneWidget, reason: 'what the server holds stands in the form');
        await _tap(tester, 'purchase-order-receive-confirm');
        expect(find.byKey(const ValueKey('purchase-order-receive-confirm')), findsNothing, reason: 'the repeated request is answered');
        expect(orders.receipts, hasLength(1));
        expect(orders.requests.toSet(), hasLength(1), reason: 'the request id stays');
      });

      for (final alone in [true, false]) {
        testWidgets('a delivery ${alone ? 'without' : 'with'} put-away stopped after a lost answer may still be saved', (tester) async {
          final w = await _world(null, alone ? _LostAnswer.new : null);
          final receiving = _Unreadable(w);
          if (alone) {
            await _open(tester, w, size, {WorkspacePermission.managePurchases});
          } else {
            await _openWith(tester, w, size, receiving);
          }
          await _tap(tester, 'purchase-order-receive-2026-0001');
          await _tap(tester, 'purchase-order-receive-confirm');
          expect(find.text(_en.stockPutAwayMayBeSaved), findsOneWidget);
          receiving.stops = true;
          if (w.repo case final _LostAnswer orders) orders.stops = true;
          await _tap(tester, 'purchase-order-receive-confirm');
          expect(find.text(_en.stockPutAwayMayBeSaved), findsOneWidget, reason: 'only the second attempt was undone');
          expect(find.textContaining('Nothing was saved'), findsNothing);
          final requests = switch (w.repo) {
            final _LostAnswer orders => orders.requests,
            _ => receiving.requests,
          };
          expect(requests, hasLength(2));
          expect(requests.toSet(), hasLength(1));
        });
      }

      testWidgets('a delivery the server refuses keeps the words of a refusal and offers no check', (tester) async {
        final w = await _world(null, (suppliers) => _LostAnswer(suppliers, refuses: true));
        await _open(tester, w, size, {WorkspacePermission.managePurchases});
        await _tap(tester, 'purchase-order-receive-2026-0001');
        await _tap(tester, 'purchase-order-receive-confirm');
        expect(find.text(_en.purchaseOrderRefused), findsOneWidget);
        expect(find.byKey(const ValueKey('purchase-order-receive-check')), findsNothing);
      });

      testWidgets('a buyer who does not manage the stock is offered no put-away', (tester) async {
        final w = await _world();
        await _open(tester, w, size, {WorkspacePermission.managePurchases});
        await _tap(tester, 'purchase-order-receive-2026-0001');
        expect(find.byKey(const ValueKey('purchase-order-receive-also')), findsNothing);
      });
    });
  }
}
