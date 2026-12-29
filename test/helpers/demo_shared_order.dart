// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order the Atelier shares with Kessler Conseil in the Demo, driven by a test from both sides.
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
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
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

/// The business that buys, and the one that sells.
const sharedOrderBuyer = demoFirstSpaceId, sharedOrderSeller = demoFreelancerSpaceId;

/// How far the two businesses are when a test begins.
enum SharedOrderUntil { proposed, accepted, confirmed }

/// Five desks and two lamps the Atelier orders at Kessler Conseil, as a test drives them from both sides.
class SharedOrderDrive {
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

  /// The order of [desks] desks, or of the line [first] in their place, made once [before] ran, [until] the two are that far.
  static Future<SharedOrderDrive> make([SharedOrderUntil until = SharedOrderUntil.confirmed, int desks = 5, PurchaseOrderLineDraft? first, void Function(SharedOrderDrive)? before]) async {
    final o = SharedOrderDrive()..buyer();
    before?.call(o);
    final draft = await o.purchases.save(
      sharedOrderBuyer,
      o.request,
      PurchaseOrderDraft(
        supplierId: 'demo-supplier-mats',
        lines: [
          first ?? PurchaseOrderLineDraft(description: 'Desk', quantity: desks.toDouble(), unit: 'pc', unitPriceCents: 10000),
          const PurchaseOrderLineDraft(description: 'Lamp', quantity: 2, unit: 'pc', unitPriceCents: 3000),
        ],
      ),
    );
    final sent = await o.purchases.markSent(sharedOrderBuyer, draft.id, draft.revision, o.request);
    o.purchaseId = sent.id;
    await o.shared.propose(
      sharedOrderBuyer,
      CounterpartKind.purchaseOrder,
      sent.id,
      partnerId: sharedOrderSeller,
      revision: sent.revision,
      requestId: o.request,
    );
    o.id = (await o.shared.of(sharedOrderBuyer))!
        .firstWhere((c) => c.documents[CounterpartKind.purchaseOrder] == sent.id)
        .id;
    if (until == SharedOrderUntil.proposed) return o;
    o.seller();
    await o.shared.accept(sharedOrderSeller, o.id, version: 1, requestId: o.request);
    if (until == SharedOrderUntil.confirmed) await o.sells([soldGoodsLine('Desk', desks, 100), soldGoodsLine('Lamp', 2, 30)]);
    return o;
  }

  /// Kessler Conseil's order, also once it does not read any more with whom it shares it.
  Future<CustomerOrder> sale() async {
    seller();
    _saleId ??= (await at(sharedOrderSeller)).documents[CounterpartKind.salesOrder];
    return sales.orderById(sharedOrderSeller, _saleId!);
  }

  /// Kessler Conseil's order has these [lines] from now on: it amends the one it confirmed, and confirms the draft.
  Future<void> sells(List<StandaloneLine> lines) async {
    var order = await sale();
    if (order.draft == null) await sales.amend(sharedOrderSeller, order.id);
    order = await sale();
    final draft = order.draft!;
    final saved = await sales.saveDraft(
      sharedOrderSeller,
      orderId: order.id,
      expectedVersion: draft.draftVersion,
      input: OrderDraftInput(
        subjectId: order.subjectId,
        orderedOn: draft.orderedOn,
        requestedOn: draft.requestedOn,
        lines: lines,
      ),
    );
    await sales.confirm(sharedOrderSeller, order.id, revision: draft.revision, version: saved.version);
  }

  /// The id of Kessler Conseil's line [description].
  Future<String> lineOf(String description) async =>
      (await sale()).current!.lines.firstWhere((l) => l.description == description).lineId!;

  /// Kessler Conseil says it ships in [days], null for no day, or its [lines] by their words.
  Future<int> ships(int? days, [Map<String, int?> lines = const {}]) async {
    DateTime? on(int? days) => days == null ? null : addCalendarDays(today, days);
    final order = await sale();
    return sales.setShipDates(
      sharedOrderSeller,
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
      sharedOrderSeller,
      GoodsDeliverySource.order,
      order.id,
      lines: {for (final MapEntry(:key, :value) in sent.entries) await lineOf(key): ExactQuantity.parse('$value')},
      requestId: as ?? request,
    );
  }

  /// Kessler Conseil says who carries its newest delivery of the order.
  Future<void> tracks(String carrier, String code) async {
    final made = await deliveries.deliveries(sharedOrderSeller, GoodsDeliverySource.order, (await sale()).id);
    await deliveries.track(sharedOrderSeller, made.last.id, DeliveryCarriage(carrier: carrier, trackingCode: code));
  }

  /// [quantity] of the line [lineNo] arrive at the Atelier, and [rejected] of it are refused at the door.
  Future<PurchaseOrderState> arrive(int lineNo, int quantity, {int rejected = 0}) async {
    buyer();
    final order = await purchases.recordReceipt(
      sharedOrderBuyer,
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
    business == sharedOrderBuyer ? buyer() : seller();
    final flags = {WorkspaceFeature.interWorkspaceOrders.dbKey: on};
    return fixture.space(DemoSpaceKey.of(business)).workspaces.setFeatureFlags(business, flags);
  }

  /// The order as [business] reads it.
  Future<Counterpart> at(String business) async {
    business == sharedOrderBuyer ? buyer() : seller();
    return (await shared.of(business))!.firstWhere((c) => c.id == id);
  }

  /// What the Atelier reads, in short as the server's test words it: the day of the order in days from today; per line
  /// shipped/on its way/proposed and its day; per delivery its lines, what came back, who carries it and what was left out.
  Future<String> way() async {
    final s = (await at(sharedOrderBuyer)).shipment;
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
StandaloneLine soldGoodsLine(String description, int quantity, int price) => StandaloneLine(
  description: description,
  quantity: '$quantity',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '$price',
  supply: 'goods',
  itemId: 'demo-item-mugs',
);
