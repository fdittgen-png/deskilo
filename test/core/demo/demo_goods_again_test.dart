// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Refused goods sent again on their order, in the Demo, by the rules of the server: what is open at the seller and at the
// buyer after a return, how much may go again, what a cancellation asks, and what the buyer of an order that is not linked says.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_expiry.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/core/demo/data/money/demo_delivery_store.dart';
import 'package:deskilo/features/money/domain/customer_order.dart' show OrderRefusal, OrderRefusalKind, OrderStatus;
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/stock/application/goods_again_refusal.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_shared_order.dart';

ExactQuantity _q(int n) => ExactQuantity.parse('$n');

/// Eight desks both businesses agreed on, with the stock of Kessler Conseil behind its deliveries.
class _Again {
  _Again(this.order, this.reversals);

  final SharedOrderDrive order;
  final DemoStockReversals reversals;

  /// The order as both confirmed it.
  static Future<_Again> make() async {
    final o = await SharedOrderDrive.make(SharedOrderUntil.confirmed, 8);
    final ledger = DemoStockLedger(sharedOrderSeller, DemoStockConfigCommands(sharedOrderSeller))
      ..onBack = () async => o.sales.onShipped?.call(sharedOrderSeller);
    final reversals = DemoStockReversals(ledger), tags = DemoStockTags();
    o.deliveries.follow(
      DemoDeliveryStore(ledger, tags, DemoStockExpiry(() => o.today, tags), (_) async => null),
      reversals,
    );
    return _Again(o, reversals);
  }

  /// The movement the last delivery of the order left with.
  Future<String> moved() async => (await deliveries()).last.movements.single;

  /// The deliveries as the page of the sales order reads them.
  Future<List<GoodsDelivery>> deliveries() async =>
      order.deliveries.deliveries(sharedOrderSeller, GoodsDeliverySource.order, (await order.sale()).id);

  /// Takes [quantity] of the goods that left with [movement] back; [again] says whether they are sent again.
  Future<void> back(String movement, int quantity, {required bool again}) => reversals.makeReturn(
    sharedOrderSeller,
    order.request,
    StockReturnKind.customer,
    [(lineId: 'l', sourceMovementId: movement, quantity: '$quantity', locationId: 'demo-place-main', note: '', again: again)],
    order.request,
  );

  /// What is still to deliver of the desks at the seller, how much of it came back, and what is still to come at the buyer.
  Future<String> open() async {
    final line = deliverableLines(goodsLinesOfQuote((await order.sale()).current!.lines), await deliveries()).first;
    final id = (await order.sale()).id;
    final taken = order.deliveries.takenOf(id, null).values.firstOrNull ?? _q(0);
    expect(taken, line.delivered, reason: 'the order and its goods section say the same');
    return '${line.left.text}(${line.openAgain.text})/${order.purchase.lines.first.remaining.text}';
  }
}

void main() {
  test('three refused desks are taken back, open on both orders, sent and received again', () async {
    final a = await _Again.make();
    await a.order.delivers({'Desk': 8, 'Lamp': 2});
    await a.order.arrive(2, 2);
    expect(await a.order.arrive(1, 5, rejected: 3), PurchaseOrderState.received);
    expect(await a.open(), '0(0)/0');
    final desks = (await a.deliveries()).single.movements.first;
    final allows = (await a.reversals.reversible(sharedOrderSeller, [desks]))[desks]!;
    expect((allows.mayGoAgain, allows.againMost), (true, _q(3)), reason: 'the buyer accepted five');

    await a.back(desks, 3, again: true);
    expect(await a.open(), '3(3)/3');
    expect(a.order.purchase.state, PurchaseOrderState.partlyReceived);
    expect(await a.order.way(), startsWith('- | 1 5/0/0,'), reason: 'nothing is on its way yet');

    await a.order.delivers({'Desk': 3});
    expect(await a.order.way(), startsWith('- | 1 8/3/3,'));
    expect(await a.order.arrive(1, 3), PurchaseOrderState.received);
    expect(await a.open(), '0(0)/0');
    expect(a.order.purchase.lines.first.receivedQuantity, _q(8));
    expect(await a.order.way(), startsWith('- | 1 8/0/0,'));
  });

  test('what the buyer accepted is not sent again, and is refused in the words of the app', () async {
    final a = await _Again.make();
    await a.order.delivers({'Desk': 8});
    await a.order.arrive(1, 5, rejected: 3);
    final desks = await a.moved();
    final refusal = await a.back(desks, 8, again: true).then<PostgrestException?>((_) => null, onError: (Object e) => e as PostgrestException);
    expect((refusal?.code, refusal?.details), (DkCode.dkq16, 'accepted,3'));
    expect((GoodsAgainRefusal.of(refusal!), GoodsAgainRefusal.mostOf(refusal)), (GoodsAgainRefusal.accepted, _q(3)));
    expect(await a.open(), '0(0)/0', reason: 'a refusal moves nothing');
    await a.back(desks, 3, again: false);
    expect(await a.open(), '0(0)/0', reason: 'closed goods are not open again');
  });

  test('a delivery on its way that is called back to go again is open at the seller, and never counted as refused', () async {
    final a = await _Again.make();
    await a.order.delivers({'Desk': 8});
    await a.back(await a.moved(), 8, again: true);
    expect(await a.open(), '8(8)/8');
    expect(await a.order.way(), startsWith('- | 1 0/0/0,'));
  });

  test('an order is cancelled once all its goods are back to go again, and nothing of it is open then', () async {
    final a = await _Again.make();
    await a.order.delivers({'Desk': 8});
    final id = (await a.order.sale()).id, desks = await a.moved();
    Future<void> cancels() => a.order.sales.cancel(sharedOrderSeller, id, reason: 'No good ones left');
    await expectLater(cancels(), throwsA(isA<OrderRefusal>()), reason: 'eight are at the customer');
    await a.back(desks, 5, again: true);
    await expectLater(cancels(), throwsA(isA<OrderRefusal>()), reason: 'three still are');
    await a.back(desks, 3, again: true);
    await cancels();
    expect((await a.deliveries()).single.again, isEmpty);
    expect((await a.reversals.reversible(sharedOrderSeller, [desks]))[desks]!.mayGoAgain, isFalse);
  });

  for (final closes in [false, true]) {
    test('an order whose goods are all back is not cancelled once its buyer has its own ${closes ? 'closed' : 'complete'}', () async {
      final a = await _Again.make();
      await a.order.delivers({'Desk': 8});
      await a.back(await a.moved(), 8, again: true);
      // the buyer books goods without waiting for the next delivery
      await a.order.arrive(1, closes ? 5 : 8);
      final booked = await a.order.arrive(2, 2);
      if (closes) {
        await a.order.purchases.closeRest(
          sharedOrderBuyer,
          a.order.purchaseId,
          a.order.purchase.revision,
          'We need no more',
          a.order.request,
        );
      } else {
        expect(booked, PurchaseOrderState.received);
      }
      final done = a.order.purchase.state, id = (await a.order.sale()).id;
      await expectLater(
        a.order.sales.cancel(sharedOrderSeller, id, reason: 'No good ones left'),
        throwsA(isA<OrderRefusal>().having((r) => r.kind, 'kind', OrderRefusalKind.buyerDone)),
      );
      expect((await a.order.sale()).status, OrderStatus.confirmed, reason: 'a refusal changes nothing at the seller');
      expect(a.order.purchase.state, done, reason: 'nor at the buyer');
    });
  }

  test('on a linked order the supplier says what comes again; the buyer is refused', () async {
    final a = await _Again.make();
    await a.order.delivers({'Desk': 8});
    await a.order.arrive(1, 5, rejected: 3);
    a.order.buyer();
    await expectLater(
      a.order.purchases.goodsAgain(sharedOrderBuyer, a.order.purchaseId, 1, _q(3), a.order.request),
      throwsA(isA<PostgrestException>().having((e) => e.details, 'details', contains('linked'))),
    );
  });

  test('pieces the order names go again together or not at all', () async {
    final a = await _Again.make();
    await a.order.delivers({'Desk': 1});
    final first = await a.moved();
    await a.order.delivers({'Desk': 1});
    final second = await a.moved();
    a.reversals.goodsGoAgain(together: (_) => {first, second});
    await expectLater(
      a.back(first, 1, again: true),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkj04)),
    );
    await a.back(first, 1, again: false);
    expect((await a.reversals.reversible(sharedOrderSeller, [second]))[second]!.againWhole, isTrue);
  });

  test('the buyer of an order that is not linked says it with the receipt and changes it later', () async {
    final o = SharedOrderDrive()..buyer();
    final draft = await o.purchases.save(
      sharedOrderBuyer,
      o.request,
      const PurchaseOrderDraft(
        supplierId: 'demo-supplier-mats',
        lines: [PurchaseOrderLineDraft(description: 'Desk', quantity: 8, unit: 'pc', unitPriceCents: 10000)],
      ),
    );
    final sent = await o.purchases.markSent(sharedOrderBuyer, draft.id, draft.revision, o.request);
    final booked = await o.purchases.recordReceipt(
      sharedOrderBuyer,
      o.request,
      PurchaseOrderReceiptDraft(
        order: sent,
        receivedOn: o.fixture.seededAt,
        quantities: {1: _q(5)},
        rejected: {1: ReceiptRejection(quantity: _q(3), reason: 'damaged', again: true)},
      ),
    );
    expect((booked.state, booked.lines.single.remaining), (PurchaseOrderState.partlyReceived, _q(3)));
    Future<PurchaseOrder> says(int quantity) => o.purchases.goodsAgain(sharedOrderBuyer, sent.id, 1, _q(quantity), o.request);
    final closed = await says(0);
    expect((closed.state, closed.lines.single.remaining), (PurchaseOrderState.received, _q(0)));
    expect((await says(3)).lines.single.remaining, _q(3));
  });
}
