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
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/money/demo_delivery_store.dart';
import 'package:deskilo/core/demo/data/money/demo_goods_delivery.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_counterpart_seed.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

const _atelier = demoFirstSpaceId, _kessler = demoFreelancerSpaceId;
const _mugs = 'demo-item-mugs';

/// How far the two businesses are when a test begins.
enum _Until { proposed, accepted, confirmed }

/// Five desks and two lamps the Atelier orders at Kessler Conseil, as a test drives them from both sides.
class _Order {
  final fixture = DemoFixture.build();
  late String id;
  late String purchaseId;
  String? _saleId;
  DemoPersona? _persona;
  int _requests = 0;

  FakeCounterpartRepository get shared => demoCounterparts(fixture);
  FakePurchaseOrderRepository get purchases => fixture.stores.at(DemoSpaceKey.home).orders;
  FakeCustomerOrderRepository get sales => demoCustomerOrders(fixture, DemoSpaceKey.freelancer);
  DemoGoodsDelivery get deliveries => demoGoodsDeliveryMade(fixture.space(DemoSpaceKey.freelancer).money)!;
  PurchaseOrder get purchase => purchases.orders.byId(purchaseId)!;
  String get request => 'request-${_requests++}';
  DateTime get today => DateTime(fixture.seededAt.year, fixture.seededAt.month, fixture.seededAt.day);

  /// The visitor is at the Atelier, or is Bruno Kessler.
  void buyer() => _be(DemoPersona.owner);
  void seller() => _be(DemoPersona.member);

  /// The visitor is [persona] from now on. A business shows its functions as whoever looks last left them, so being the same
  /// one again changes nothing.
  void _be(DemoPersona persona) {
    if (_persona == persona) return;
    fixture.becomePersona(persona);
    _persona = persona;
  }

  /// The order, [until] the two are that far.
  static Future<_Order> make([_Until until = _Until.confirmed]) async {
    final o = _Order()..buyer();
    final draft = await o.purchases.save(
      _atelier,
      o.request,
      const PurchaseOrderDraft(
        supplierId: 'demo-supplier-mats',
        lines: [
          PurchaseOrderLineDraft(description: 'Desk', quantity: 5, unit: 'pc', unitPriceCents: 10000),
          PurchaseOrderLineDraft(description: 'Lamp', quantity: 2, unit: 'pc', unitPriceCents: 3000),
        ],
      ),
    );
    final sent = await o.purchases.markSent(_atelier, draft.id, draft.revision, o.request);
    o.purchaseId = sent.id;
    await o.shared.propose(
      _atelier,
      CounterpartKind.purchaseOrder,
      sent.id,
      partnerId: _kessler,
      revision: sent.revision,
      requestId: o.request,
    );
    o.id = (await o.shared.of(_atelier))!
        .firstWhere((c) => c.documents[CounterpartKind.purchaseOrder] == sent.id)
        .id;
    if (until == _Until.proposed) return o;
    o.seller();
    await o.shared.accept(_kessler, o.id, version: 1, requestId: o.request);
    if (until == _Until.confirmed) await o.sells([_line('Desk', 5, 100), _line('Lamp', 2, 30)]);
    return o;
  }

  /// Kessler Conseil's order, also once it does not read any more with whom it shares it.
  Future<CustomerOrder> sale() async {
    seller();
    _saleId ??= (await at(_kessler)).documents[CounterpartKind.salesOrder];
    return sales.orderById(_kessler, _saleId!);
  }

  /// Kessler Conseil's order has these [lines] from now on: it amends the one it confirmed, and confirms the draft.
  Future<void> sells(List<StandaloneLine> lines) async {
    var order = await sale();
    if (order.draft == null) await sales.amend(_kessler, order.id);
    order = await sale();
    final draft = order.draft!;
    final saved = await sales.saveDraft(
      _kessler,
      orderId: order.id,
      expectedVersion: draft.draftVersion,
      input: OrderDraftInput(
        subjectId: order.subjectId,
        orderedOn: draft.orderedOn,
        requestedOn: draft.requestedOn,
        lines: lines,
      ),
    );
    await sales.confirm(_kessler, order.id, revision: draft.revision, version: saved.version);
  }

  /// The id of Kessler Conseil's line [description].
  Future<String> lineOf(String description) async =>
      (await sale()).current!.lines.firstWhere((l) => l.description == description).lineId!;

  /// Kessler Conseil says it ships in [days], null for no day, or its [lines] by their words.
  Future<int> ships(int? days, [Map<String, int?> lines = const {}]) async {
    DateTime? on(int? days) => days == null ? null : addCalendarDays(today, days);
    final order = await sale();
    return sales.setShipDates(
      _kessler,
      order.id,
      expectedVersion: order.ship.version,
      input: OrderShipDatesInput(
        orderDay: on(days),
        lines: {for (final MapEntry(:key, :value) in lines.entries) await lineOf(key): on(value)},
      ),
    );
  }

  /// Kessler Conseil delivers the quantities [sent] by the words of their lines.
  Future<DeliveryMade> delivers(Map<String, int> sent, {String? as}) async {
    final order = await sale();
    return deliveries.deliver(
      _kessler,
      GoodsDeliverySource.order,
      order.id,
      lines: {for (final MapEntry(:key, :value) in sent.entries) await lineOf(key): ExactQuantity.parse('$value')},
      requestId: as ?? request,
    );
  }

  /// Kessler Conseil says who carries its newest delivery of the order.
  Future<void> tracks(String carrier, String code) async {
    final made = await deliveries.deliveries(_kessler, GoodsDeliverySource.order, (await sale()).id);
    await deliveries.track(_kessler, made.last.id, DeliveryCarriage(carrier: carrier, trackingCode: code));
  }

  /// [quantity] of the line [lineNo] arrive at the Atelier, and [rejected] of it are refused at the door.
  Future<PurchaseOrderState> arrive(int lineNo, int quantity, {int rejected = 0}) async {
    buyer();
    final order = await purchases.recordReceipt(
      _atelier,
      request,
      PurchaseOrderReceiptDraft(
        order: purchase,
        receivedOn: fixture.seededAt,
        quantities: {lineNo: ExactQuantity.parse('$quantity')},
        rejected: {
          if (rejected > 0)
            lineNo: ReceiptRejection(quantity: ExactQuantity.parse('$rejected'), reason: 'damaged'),
        },
      ),
    );
    return order.state;
  }

  /// The visitor switches the shared orders of [business] on or off there.
  Future<void> switches(String business, {required bool on}) {
    business == _atelier ? buyer() : seller();
    final flags = {WorkspaceFeature.interWorkspaceOrders.dbKey: on};
    return fixture.space(DemoSpaceKey.of(business)).workspaces.setFeatureFlags(business, flags);
  }

  /// The order as [business] reads it.
  Future<Counterpart> at(String business) async {
    business == _atelier ? buyer() : seller();
    return (await shared.of(business))!.firstWhere((c) => c.id == id);
  }

  /// What the Atelier reads, in short as the server's test words it: the day of the order in days from today; per line
  /// shipped/on its way/proposed and its day; per delivery its lines, what came back, who carries it and what was left out.
  Future<String> way() async {
    final s = (await at(_atelier)).shipment;
    if (s == null) return 'nothing';
    String day(DateTime? on) => on == null ? '-' : '${on.difference(today).inHours / 24}'.split('.').first;
    return [
      day(s.shipsOn),
      [
        for (final l in s.lines)
          '${l.lineNo} ${l.shipped.text}/${l.onTheWay.text}/${l.proposed.text}'
              '${l.shipsOn == null ? '' : ' +${day(l.shipsOn)}'}',
      ].join(', '),
      if (s.deliveries.isNotEmpty)
        [
          for (final d in s.deliveries)
            [
              '#${d.number}',
              [
                for (final l in d.lines)
                  '${l.lineNo}x${l.quantity.text}${l.takenBack.isZero ? '' : '-${l.takenBack.text}'}',
              ].join('+'),
              if (d.carrier.isNotEmpty) d.carrier,
              if (d.trackingCode.isNotEmpty) d.trackingCode,
              if (d.takenBack) 'taken back',
              if (d.leftOut > 0) 'without ${d.leftOut}',
            ].join(' '),
        ].join(', '),
    ].join(' | ');
  }
}

/// A line of goods Kessler Conseil sells; what leaves a stock for it, where there is one, is a mug.
StandaloneLine _line(String description, int quantity, int price) => StandaloneLine(
  description: description,
  quantity: '$quantity',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '$price',
  supply: 'goods',
  itemId: _mugs,
);

void main() {
  test('the day is said, moved, said for one line and taken back; the order stays as it was sent', () async {
    final o = await _Order.make();
    final before = o.purchase;
    expect(await o.way(), 'nothing');
    await o.ships(10);
    expect(await o.way(), '10 | 1 0/0/0 +10, 2 0/0/0 +10');
    expect((o.purchase.revision, o.purchase.expectedOn, o.purchase.state), (before.revision, before.expectedOn, before.state));
    expect((o.purchase.sellerShipsOn, o.purchase.expectedDay), (addCalendarDays(o.today, 10), addCalendarDays(o.today, 10)));
    final sync = (await o.at(_atelier)).sync!;
    expect((sync.state, sync.asks.length), (CounterpartSyncState.inSync, 0), reason: 'nothing waits for an answer');
    await o.ships(14);
    expect(await o.way(), '14 | 1 0/0/0 +14, 2 0/0/0 +14');
    await o.ships(null, {'Desk': 12, 'Lamp': null});
    expect(await o.way(), '- | 1 0/0/0 +12, 2 0/0/0');
    await o.ships(null, {'Desk': null});
    expect(await o.way(), 'nothing');
  });

  test('deliveries, a carrier said later, and what is left on its way after each receipt', () async {
    final o = await _Order.make();
    final before = o.purchase, receipts = o.purchases.receipts.length;
    await o.delivers({'Desk': 3}, as: 'first');
    expect(await o.way(), '- | 1 3/3/3, 2 0/0/0 | #1 1x3');
    final received = o.purchase.lines.first.receivedQuantity;
    expect((o.purchase.revision, received, o.purchases.receipts.length), (before.revision, ExactQuantity.zero, receipts));
    expect((await o.delivers({'Desk': 3}, as: 'first')).replayed, isTrue);
    await o.shared.shipped(_kessler);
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
    final seller = await o.at(_kessler);
    expect(seller.shipment, isNull, reason: 'the seller reads nothing of what the buyer was told or received');
  });

  test('what arrived whole, was rejected, or is more than was told leaves nothing on its way', () async {
    final all = await _Order.make();
    await all.delivers({'Desk': 3});
    await all.arrive(1, 3);
    expect(await all.way(), '- | 1 3/0/0, 2 0/0/0 | #1 1x3');
    final more = await _Order.make();
    await more.delivers({'Desk': 3});
    await more.arrive(1, 5);
    expect(await more.way(), '- | 1 3/0/0, 2 0/0/0 | #1 1x3');
    final rejected = await _Order.make();
    await rejected.delivers({'Desk': 3});
    await rejected.arrive(1, 1, rejected: 1);
    expect(await rejected.way(), '- | 1 3/1/1, 2 0/0/0 | #1 1x3');
  });

  test('goods that went back are said on their delivery, which stays', () async {
    final o = await _Order.make();
    final ledger = DemoStockLedger(_kessler, DemoStockConfigCommands(_kessler))
      ..onBack = () async => o.sales.onShipped?.call(_kessler);
    final reversals = DemoStockReversals(ledger), tags = DemoStockTags();
    o.deliveries.store = DemoDeliveryStore(ledger, tags, DemoStockExpiry(() => o.today, tags), (_) async => null);
    final made = await o.delivers({'Desk': 3});
    expect(await o.way(), '- | 1 3/3/3, 2 0/0/0 | #1 1x3');
    final moved = ledger.sold.of(made.deliveryId).single.movements.single.movementId;

    /// Kessler Conseil corrects the movement [source] by [quantity]; what that wrote.
    Future<String> corrects(String source, int quantity) async => (await reversals.makeReturn(
      _kessler,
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
    final o = await _Order.make();
    final ledger = DemoStockLedger(_kessler, DemoStockConfigCommands(_kessler))
      ..onBack = () async => o.sales.onShipped?.call(_kessler);
    final reversals = DemoStockReversals(ledger), tags = DemoStockTags();
    o.deliveries.store = DemoDeliveryStore(ledger, tags, DemoStockExpiry(() => o.today, tags), (_) async => null);
    final made = await o.delivers({'Desk': 3});
    await o.arrive(1, 2, rejected: 1);
    final moved = ledger.sold.of(made.deliveryId).single.movements.single.movementId;
    await reversals.makeReturn(
      _kessler,
      o.request,
      StockReturnKind.correction,
      [(lineId: 'l', sourceMovementId: moved, quantity: '1', locationId: null, note: '', again: null)],
      o.request,
    );
    await o.delivers({'Desk': 2});
    expect(await o.way(), startsWith('- | 1 4/2/2,'));
  });

  test('a line the buyer has not agreed to is counted without its words, and told once it is', () async {
    final o = await _Order.make();
    await o.sells([...(await o.sale()).current!.lines, _line('Shelf', 2, 50)]);
    await o.delivers({'Desk': 1, 'Shelf': 2});
    expect(await o.way(), '- | 1 1/1/1, 2 0/0/0 | #1 1x1 without 1');
    await o.ships(null, {'Shelf': 9});
    expect(await o.way(), '- | 1 1/1/1, 2 0/0/0 | #1 1x1 without 1');
    final ask = (await o.at(_atelier)).sync!.toAnswer!;
    await o.shared.acceptChange(_atelier, ask, requestId: o.request);
    expect(await o.way(), '- | 1 1/1/1, 2 0/0/0, 3 2/2/2 +9 | #1 1x1+3x2');
  });

  test('a proposal and a seller that has only a draft say nothing', () async {
    expect(await (await _Order.make(_Until.proposed)).way(), 'nothing');
    expect(await (await _Order.make(_Until.accepted)).way(), 'nothing');
  });

  test('a draft of the buyer takes nothing, and what stands once it is ordered', () async {
    final o = _Order()..seller();
    final saved = await o.sales.saveDraft(
      _kessler,
      input: OrderDraftInput(subjectId: 'kessler-customer-atelier', orderedOn: o.today, lines: [_line('Desk', 5, 100)]),
    );
    final draft = (await o.sales.orderById(_kessler, saved.orderId)).draft!;
    await o.sales.confirm(_kessler, saved.orderId, revision: draft.revision, version: draft.draftVersion);
    await o.shared.propose(
      _kessler,
      CounterpartKind.salesOrder,
      saved.orderId,
      partnerId: _atelier,
      revision: draft.revision,
      requestId: o.request,
    );
    o.id = (await o.shared.of(_kessler))!
        .firstWhere((c) => c.documents[CounterpartKind.salesOrder] == saved.orderId)
        .id;
    await o.ships(8);
    await o.delivers({'Desk': 3});
    expect(await o.way(), 'nothing', reason: 'a proposal tells nothing');
    final made = await o.shared.accept(_atelier, o.id, version: 1, requestId: o.request);
    o.purchaseId = made.documentId;
    expect((o.purchase.state, await o.way()), (PurchaseOrderState.draft, 'nothing'));
    final sent = await o.purchases.markSent(_atelier, o.purchaseId, o.purchase.revision, 'send');
    expect(sent.lines.single.sellerShipsOn, addCalendarDays(o.today, 8), reason: 'the answer has the day already');
    expect(await o.way(), '8 | 1 3/3/3 +8 | #1 1x3');
  });

  test('a cancelled order takes nothing, a closed one nothing new', () async {
    final gone = await _Order.make();
    gone.buyer();
    await gone.purchases.cancel(_atelier, gone.purchaseId, gone.purchase.revision, 'Not needed', gone.request);
    await gone.ships(5);
    await gone.delivers({'Desk': 3});
    expect(await gone.way(), 'nothing');
    final closed = await _Order.make();
    await closed.delivers({'Desk': 3});
    await closed.arrive(1, 1);
    await closed.purchases.closeRest(_atelier, closed.purchaseId, closed.purchase.revision, 'Enough', closed.request);
    await closed.delivers({'Desk': 2});
    expect(await closed.way(), '- | 1 3/2/0, 2 0/0/0 | #1 1x3');
  });

  test('off at either side nothing is told; on again what stands is, once; the link ended, it is kept', () async {
    final o = await _Order.make();
    await o.delivers({'Desk': 1});
    await o.switches(_kessler, on: false);
    await o.ships(6);
    await o.delivers({'Desk': 1});
    expect(o.purchase.sellerShipsOn, isNull, reason: 'the commands go through, and the Atelier is told nothing');
    await o.switches(_kessler, on: true);
    expect(o.purchase.sellerShipsOn, addCalendarDays(o.today, 6), reason: 'the order has it before anybody looks');
    expect(await o.way(), '6 | 1 2/2/2 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1');
    await o.switches(_atelier, on: false);
    await o.delivers({'Desk': 1});
    o.buyer();
    expect(await o.shared.of(_atelier), isEmpty, reason: 'without the function the Atelier reads no shared order');
    await o.switches(_atelier, on: true);
    expect(await o.way(), '6 | 1 3/3/3 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1, #3 1x1');
    o.shared.end(o.id);
    await o.ships(20);
    await o.delivers({'Desk': 1});
    expect(await o.way(), '6 | 1 3/3/3 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1, #3 1x1');
  });

  test('what is on order is expected on the seller\'s day, the line\'s before the order\'s', () async {
    final o = await _Order.make();
    o.buyer();
    final wanted = addCalendarDays(o.today, 4), item = o.purchases.services().first.id;
    final draft = await o.purchases.save(
      _atelier,
      o.request,
      PurchaseOrderDraft(
        supplierId: 'demo-supplier-mats',
        expectedOn: wanted,
        lines: [PurchaseOrderLineDraft(serviceId: item, description: 'X', quantity: 5, unit: 'pc', unitPriceCents: 100)],
      ),
    );
    DateTime? expected() => o.purchases.openLines.firstWhere((l) => l.orderId == draft.id).expectedOn;
    await o.purchases.markSent(_atelier, draft.id, draft.revision, o.request);
    expect(expected(), wanted);
    o.purchases.sellerShips(draft.id, addCalendarDays(o.today, 9), const {});
    expect(expected(), addCalendarDays(o.today, 9));
    o.purchases.sellerShips(draft.id, addCalendarDays(o.today, 9), {1: addCalendarDays(o.today, 6)});
    expect(expected(), addCalendarDays(o.today, 6));
  });
}
