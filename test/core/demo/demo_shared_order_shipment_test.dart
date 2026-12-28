// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Kessler Conseil ships of an order the Atelier shares with it, told to the Atelier in the Demo by the server's rules:
// the cases of supabase/tests/database/1440_partner_order_shipment.sql, one by one. Nothing of it is a receipt, and Kessler
// Conseil's command goes through whatever the Atelier's order is.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_expiry.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/data/money/demo_delivery_store.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_shared_order.dart';

void main() {
  test('the day is said, moved, said for one line and taken back; the order stays as it was sent', () async {
    final o = await SharedOrderDrive.make();
    final before = o.purchase;
    expect(await o.way(), 'nothing');
    await o.ships(10);
    expect(await o.way(), '10 | 1 0/0/0 +10, 2 0/0/0 +10');
    expect((o.purchase.revision, o.purchase.expectedOn, o.purchase.state), (before.revision, before.expectedOn, before.state));
    expect((o.purchase.sellerShipsOn, o.purchase.expectedDay), (addCalendarDays(o.today, 10), addCalendarDays(o.today, 10)));
    final sync = (await o.at(sharedOrderBuyer)).sync!;
    expect((sync.state, sync.asks.length), (CounterpartSyncState.inSync, 0), reason: 'nothing waits for an answer');
    await o.ships(14);
    expect(await o.way(), '14 | 1 0/0/0 +14, 2 0/0/0 +14');
    await o.ships(null, {'Desk': 12, 'Lamp': null});
    expect(await o.way(), '- | 1 0/0/0 +12, 2 0/0/0');
    await o.ships(null, {'Desk': null});
    expect(await o.way(), 'nothing');
  });

  test('deliveries, a carrier said later, and what is left on its way after each receipt', () async {
    final o = await SharedOrderDrive.make();
    final before = o.purchase, receipts = o.purchases.receipts.length;
    await o.delivers({'Desk': 3}, as: 'first');
    expect(await o.way(), '- | 1 3/3/3, 2 0/0/0 | #1 1x3');
    final received = o.purchase.lines.first.receivedQuantity;
    expect((o.purchase.revision, received, o.purchases.receipts.length), (before.revision, ExactQuantity.zero, receipts));
    expect((await o.delivers({'Desk': 3}, as: 'first')).replayed, isTrue);
    await o.shared.shipped(sharedOrderSeller);
    expect(await o.way(), '- | 1 3/3/3, 2 0/0/0 | #1 1x3', reason: 'told again it is one delivery');
    await o.tracks('Colissimo', '6A123');
    expect(await o.way(), '- | 1 3/3/3, 2 0/0/0 | #1 1x3 Colissimo 6A123');
    await o.tracks('', '');
    expect(await o.way(), '- | 1 3/3/3, 2 0/0/0 | #1 1x3');
    expect(await o.arrive(1, 2), PurchaseOrderState.partlyReceived);
    expect(await o.way(), '- | 1 3/1/1, 2 0/0/0 | #1 1x3');
    await o.delivers({'Desk': 2, 'Lamp': 2});
    expect(await o.way(), '- | 1 5/3/3, 2 2/2/2 | #1 1x3, #2 1x2+2x2');
    await o.arrive(1, 3);
    expect(await o.arrive(2, 2), PurchaseOrderState.received);
    expect(await o.way(), '- | 1 5/0/0, 2 2/0/0 | #1 1x3, #2 1x2+2x2');
    await o.tracks('DHL', 'X1');
    await o.ships(3);
    expect(o.purchase.sellerShipsOn, isNull, reason: 'an order that was received whole takes no day');
    final seller = await o.at(sharedOrderSeller);
    expect(seller.shipment, isNull, reason: 'the seller reads nothing of what the buyer was told or received');
  });

  test('what arrived whole, was rejected, or is more than was told leaves nothing on its way', () async {
    final all = await SharedOrderDrive.make();
    await all.delivers({'Desk': 3});
    await all.arrive(1, 3);
    expect(await all.way(), '- | 1 3/0/0, 2 0/0/0 | #1 1x3');
    final more = await SharedOrderDrive.make();
    await more.delivers({'Desk': 3});
    await more.arrive(1, 5);
    expect(await more.way(), '- | 1 3/0/0, 2 0/0/0 | #1 1x3');
    final rejected = await SharedOrderDrive.make();
    await rejected.delivers({'Desk': 3});
    await rejected.arrive(1, 1, rejected: 1);
    expect(await rejected.way(), '- | 1 3/1/1, 2 0/0/0 | #1 1x3');
  });

  test('goods that went back are said on their delivery, which stays', () async {
    final o = await SharedOrderDrive.make();
    final ledger = DemoStockLedger(sharedOrderSeller, DemoStockConfigCommands(sharedOrderSeller))
      ..onBack = () async => o.sales.onShipped?.call(sharedOrderSeller);
    final reversals = DemoStockReversals(ledger), tags = DemoStockTags();
    o.deliveries.store = DemoDeliveryStore(ledger, tags, DemoStockExpiry(() => o.today, tags), (_) async => null);
    final made = await o.delivers({'Desk': 3});
    expect(await o.way(), '- | 1 3/3/3, 2 0/0/0 | #1 1x3');
    final moved = ledger.sold.of(made.deliveryId).single.movements.single.movementId;

    /// Kessler Conseil corrects the movement [source] by [quantity]; what that wrote.
    Future<String> corrects(String source, int quantity) async => (await reversals.makeReturn(
      sharedOrderSeller,
      o.request,
      StockReturnKind.correction,
      [(lineId: 'l', sourceMovementId: source, quantity: '$quantity', locationId: null, note: '', again: null)],
      o.request,
    )).movementIds.single;

    final back = await corrects(moved, 1);
    expect(await o.way(), '- | 1 2/2/2, 2 0/0/0 | #1 1x3-1');
    await corrects(moved, 2);
    expect(await o.way(), '- | 1 0/0/0, 2 0/0/0 | #1 1x3-3 taken back');
    await corrects(back, 1);
    expect(await o.way(), '- | 1 1/1/1, 2 0/0/0 | #1 1x3-2', reason: 'what came back by mistake is gone again');
  });

  test('goods refused, taken back and sent again are off what is on its way once', () async {
    final o = await SharedOrderDrive.make();
    final ledger = DemoStockLedger(sharedOrderSeller, DemoStockConfigCommands(sharedOrderSeller))
      ..onBack = () async => o.sales.onShipped?.call(sharedOrderSeller);
    final reversals = DemoStockReversals(ledger), tags = DemoStockTags();
    o.deliveries.store = DemoDeliveryStore(ledger, tags, DemoStockExpiry(() => o.today, tags), (_) async => null);
    final made = await o.delivers({'Desk': 3});
    await o.arrive(1, 2, rejected: 1);
    final moved = ledger.sold.of(made.deliveryId).single.movements.single.movementId;
    await reversals.makeReturn(
      sharedOrderSeller,
      o.request,
      StockReturnKind.correction,
      [(lineId: 'l', sourceMovementId: moved, quantity: '1', locationId: null, note: '', again: null)],
      o.request,
    );
    await o.delivers({'Desk': 2});
    expect(await o.way(), startsWith('- | 1 4/2/2,'));
  });

  test('a line the buyer has not agreed to is counted without its words, and told once it is', () async {
    final o = await SharedOrderDrive.make();
    await o.sells([...(await o.sale()).current!.lines, soldGoodsLine('Shelf', 2, 50)]);
    await o.delivers({'Desk': 1, 'Shelf': 2});
    expect(await o.way(), '- | 1 1/1/1, 2 0/0/0 | #1 1x1 without 1');
    await o.ships(null, {'Shelf': 9});
    expect(await o.way(), '- | 1 1/1/1, 2 0/0/0 | #1 1x1 without 1');
    final ask = (await o.at(sharedOrderBuyer)).sync!.toAnswer!;
    await o.shared.acceptChange(sharedOrderBuyer, ask, requestId: o.request);
    expect(await o.way(), '- | 1 1/1/1, 2 0/0/0, 3 2/2/2 +9 | #1 1x1+3x2');
  });

  test('a proposal and a seller that has only a draft say nothing', () async {
    expect(await (await SharedOrderDrive.make(SharedOrderUntil.proposed)).way(), 'nothing');
    expect(await (await SharedOrderDrive.make(SharedOrderUntil.accepted)).way(), 'nothing');
  });

  test('a draft of the buyer takes nothing, and what stands once it is ordered', () async {
    final o = SharedOrderDrive()..seller();
    final saved = await o.sales.saveDraft(
      sharedOrderSeller,
      input: OrderDraftInput(subjectId: 'kessler-customer-atelier', orderedOn: o.today, lines: [soldGoodsLine('Desk', 5, 100)]),
    );
    final draft = (await o.sales.orderById(sharedOrderSeller, saved.orderId)).draft!;
    await o.sales.confirm(sharedOrderSeller, saved.orderId, revision: draft.revision, version: draft.draftVersion);
    await o.shared.propose(
      sharedOrderSeller,
      CounterpartKind.salesOrder,
      saved.orderId,
      partnerId: sharedOrderBuyer,
      revision: draft.revision,
      requestId: o.request,
    );
    o.id = (await o.shared.of(sharedOrderSeller))!
        .firstWhere((c) => c.documents[CounterpartKind.salesOrder] == saved.orderId)
        .id;
    await o.ships(8);
    await o.delivers({'Desk': 3});
    expect(await o.way(), 'nothing', reason: 'a proposal tells nothing');
    final made = await o.shared.accept(sharedOrderBuyer, o.id, version: 1, requestId: o.request);
    o.purchaseId = made.documentId;
    expect((o.purchase.state, await o.way()), (PurchaseOrderState.draft, 'nothing'));
    final sent = await o.purchases.markSent(sharedOrderBuyer, o.purchaseId, o.purchase.revision, 'send');
    expect(sent.lines.single.sellerShipsOn, addCalendarDays(o.today, 8), reason: 'the answer has the day already');
    expect(await o.way(), '8 | 1 3/3/3 +8 | #1 1x3');
  });

  test('a cancelled order takes nothing, a closed one nothing new', () async {
    final gone = await SharedOrderDrive.make();
    gone.buyer();
    await gone.purchases.cancel(sharedOrderBuyer, gone.purchaseId, gone.purchase.revision, 'Not needed', gone.request);
    await gone.ships(5);
    await gone.delivers({'Desk': 3});
    expect(await gone.way(), 'nothing');
    final closed = await SharedOrderDrive.make();
    await closed.delivers({'Desk': 3});
    await closed.arrive(1, 1);
    await closed.purchases.closeRest(sharedOrderBuyer, closed.purchaseId, closed.purchase.revision, 'Enough', closed.request);
    await closed.delivers({'Desk': 2});
    expect(await closed.way(), '- | 1 3/2/0, 2 0/0/0 | #1 1x3');
  });

  test('off at either side nothing is told; on again what stands is, once; the link ended, it is kept', () async {
    final o = await SharedOrderDrive.make();
    await o.delivers({'Desk': 1});
    await o.switches(sharedOrderSeller, on: false);
    await o.ships(6);
    await o.delivers({'Desk': 1});
    expect(o.purchase.sellerShipsOn, isNull, reason: 'the commands go through, and the Atelier is told nothing');
    await o.switches(sharedOrderSeller, on: true);
    expect(o.purchase.sellerShipsOn, addCalendarDays(o.today, 6), reason: 'the order has it before anybody looks');
    expect(await o.way(), '6 | 1 2/2/2 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1');
    await o.switches(sharedOrderBuyer, on: false);
    await o.delivers({'Desk': 1});
    o.buyer();
    expect(await o.shared.of(sharedOrderBuyer), isEmpty, reason: 'without the function the Atelier reads no shared order');
    await o.switches(sharedOrderBuyer, on: true);
    expect(await o.way(), '6 | 1 3/3/3 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1, #3 1x1');
    o.shared.end(o.id);
    await o.ships(20);
    await o.delivers({'Desk': 1});
    expect(await o.way(), '6 | 1 3/3/3 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1, #3 1x1');
  });

  test('what is on order is expected on the seller\'s day, the line\'s before the order\'s', () async {
    final o = await SharedOrderDrive.make();
    o.buyer();
    final wanted = addCalendarDays(o.today, 4), item = o.purchases.services().first.id;
    final draft = await o.purchases.save(
      sharedOrderBuyer,
      o.request,
      PurchaseOrderDraft(
        supplierId: 'demo-supplier-mats',
        expectedOn: wanted,
        lines: [PurchaseOrderLineDraft(serviceId: item, description: 'X', quantity: 5, unit: 'pc', unitPriceCents: 100)],
      ),
    );
    DateTime? expected() => o.purchases.openLines.firstWhere((l) => l.orderId == draft.id).expectedOn;
    await o.purchases.markSent(sharedOrderBuyer, draft.id, draft.revision, o.request);
    expect(expected(), wanted);
    o.purchases.sellerShips(draft.id, addCalendarDays(o.today, 9), const {});
    expect(expected(), addCalendarDays(o.today, 9));
    o.purchases.sellerShips(draft.id, addCalendarDays(o.today, 9), {1: addCalendarDays(o.today, 6)});
    expect(expected(), addCalendarDays(o.today, 6));
  });
}
