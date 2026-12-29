// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order the Atelier and Kessler Conseil both have, changed on either side in the Demo: what one says waits for the other,
// an answer makes the two equal or says why they are not, and what is taken over by itself is, in the right of the person who
// set that.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_counterpart_seed.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoBillingPartyLinks;
import 'package:deskilo/core/demo/seed/demo_party_link_seed.dart' show demoPartyLinks;
import 'package:deskilo/features/money/domain/party_link.dart' show PartyLinkKind;
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _atelier = demoFirstSpaceId, _kessler = demoFreelancerSpaceId;

/// A refusal with the server's [code] and [detail].
Matcher _refused(String code, [Object? detail = anything]) => throwsA(
  isA<PostgrestException>().having((e) => e.code, 'code', code).having((e) => e.details, 'details', detail),
);

/// One order of the Atelier at Kessler Conseil, twelve cork blocks, as a test drives it from both sides.
class _Order {
  _Order._(this.fixture);

  final DemoFixture fixture;
  late String id;
  late String purchaseId;
  int _requests = 0;

  FakeCounterpartRepository get shared => demoCounterparts(fixture);
  FakePurchaseOrderRepository get purchases => fixture.stores.at(DemoSpaceKey.home).orders;
  FakeCustomerOrderRepository get sales => demoCustomerOrders(fixture, DemoSpaceKey.freelancer);
  PurchaseOrder get purchase => purchases.orders.byId(purchaseId)!;

  /// A request of its own.
  String get request => 'request-${_requests++}';

  /// The Atelier sent its order to Kessler Conseil; [before] runs ahead of that.
  static Future<_Order> sent({Future<void> Function(_Order o)? before}) async {
    final o = _Order._(DemoFixture.build());
    await before?.call(o);
    o.buyer();
    final draft = await o.purchases.save(
      _atelier,
      o.request,
      const PurchaseOrderDraft(
        supplierId: 'demo-supplier-mats',
        lines: [PurchaseOrderLineDraft(description: 'Balance board', quantity: 12, unit: 'pc', unitPriceCents: 650)],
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
    return o;
  }

  /// The order accepted and confirmed by Kessler Conseil: both have it, and both say the same.
  static Future<_Order> joined({Future<void> Function(_Order o)? before}) async {
    final o = await sent(before: before);
    o.seller();
    await o.shared.accept(_kessler, o.id, version: 1, requestId: o.request);
    await o.confirm();
    return o;
  }

  /// Kessler Conseil's quote for the mats accepted by the Atelier, whose order is sent with it, and the sales order Kessler
  /// Conseil made from the quote and confirmed.
  static Future<_Order> quoted() async {
    final o = _Order._(DemoFixture.build())..buyer();
    final quote = (await o.shared.of(_atelier))!.firstWhere((c) => c.origin == CounterpartKind.quote);
    o.id = quote.id;
    final made = await o.shared.accept(_atelier, quote.id, version: quote.version, requestId: o.request);
    o
      ..purchaseId = made.documentId
      ..seller();
    await o.sales.fromQuote(_kessler, o.shared.senderOf(quote.id).documentId);
    await o.confirm();
    return o;
  }

  /// The visitor is at the Atelier, where alone they have a right.
  void buyer() => fixture.becomePersona(DemoPersona.owner);

  /// The visitor is Bruno Kessler.
  void seller() => fixture.becomePersona(DemoPersona.member);

  /// The order as [business] reads it.
  Future<Counterpart> at(String business) async {
    business == _atelier ? buyer() : seller();
    return (await shared.of(business))!.firstWhere((c) => c.id == id);
  }

  /// How the two stand for [business].
  Future<CounterpartSync> sync(String business) async => (await at(business)).sync!;

  /// The sales order at Kessler Conseil.
  Future<CustomerOrder> sale() async =>
      sales.orderById(_kessler, (await at(_kessler)).documents[CounterpartKind.salesOrder]!);

  /// Kessler Conseil confirms the draft of its order.
  Future<void> confirm() async {
    final order = await sale();
    final draft = order.draft!;
    await sales.confirm(_kessler, order.id, revision: draft.revision, version: draft.draftVersion);
  }

  /// Kessler Conseil changes its order to [quantity] pieces and confirms it.
  Future<void> sellerSays(num quantity) async {
    var order = await sale();
    if (order.draft == null) await sales.amend(_kessler, order.id);
    order = await sale();
    final draft = order.draft!;
    await sales.saveDraft(
      _kessler,
      orderId: order.id,
      expectedVersion: draft.draftVersion,
      input: OrderDraftInput(
        subjectId: order.subjectId,
        orderedOn: draft.orderedOn,
        requestedOn: draft.requestedOn,
        lines: [for (final l in draft.lines) l.copyWith(quantity: '$quantity')],
      ),
    );
    await confirm();
  }

  /// The Atelier wishes [quantity] pieces.
  Future<void> wish(num quantity, {String? as}) async {
    final own = (await sync(_atelier)).mine.terms!;
    await shared.wish(
      _atelier,
      id,
      revision: purchase.revision,
      lines: [(id: own.lines.single.id, quantity: quantity, description: '', unit: '', articleCode: '')],
      wantedOn: own.wantedOn,
      requestId: as ?? request,
    );
  }

  /// [quantity] pieces arrive at the Atelier.
  Future<void> arrive(int quantity) async {
    await purchases.recordReceipt(
      _atelier,
      request,
      PurchaseOrderReceiptDraft(
        order: purchase,
        receivedOn: fixture.seededAt,
        quantities: {1: ExactQuantity.parse('$quantity')},
      ),
    );
  }

  /// The supplier's bill [reference] for the order waits for approval at the Atelier.
  void bill(String reference) {
    fixture.stores
        .at(DemoSpaceKey.home)
        .buying
        .purchases
        .addPendingBill(
          PurchaseDetail(
            summary: PurchaseSummary(
              id: 'bill-$reference',
              kind: PurchaseKind.bill,
              state: PurchaseState.draft,
              category: 'Goods',
              reference: reference,
              currency: 'EUR',
              grossCents: 7800,
              receivedOn: fixture.seededAt,
            ),
            revision: 1,
            lines: const [],
            sources: const [],
            supplierName: 'Bruno Kessler',
          ),
        );
    purchases.billOrders['bill-$reference'] = purchaseId;
  }

  /// The one who sells ([_kessler]) or buys switches on, in the name of whoever works there, that it takes over by itself.
  /// Within [limit]; null leaves the one the Demo's pair has.
  Future<void> automatic(
    String business, {
    bool on = true,
    LinkAutoLimit? limit = const LinkAutoLimit(percentTenths: 1000),
  }) async {
    business == _atelier ? buyer() : seller();
    final link = business == _atelier
        ? (await demoPartyLinks(fixture, fixture.stores.at(DemoSpaceKey.home).buying.suppliers)
                  .linksOf(_atelier, PartyLinkKind.supplier))
              .firstWhere((l) => l.targetWorkspaceId == _kessler)
              .id
        : (await demoBillingPartyLinks(fixture).linksOf(_kessler)).firstWhere((l) => l.targetWorkspaceId == _atelier).id;
    await shared.setAutoAccept(business, link, on: on, requestId: request);
    if (limit != null) await shared.setAutoLimit(business, link, limit, requestId: request);
  }
}

/// The state and the reason of [sync].
(CounterpartSyncState, CounterpartSyncReason?) _stand(CounterpartSync sync) => (sync.state, sync.reason);

void main() {
  test('what the seller confirms otherwise waits for the buyer, is accepted, and is equal on both sides', () async {
    final o = await _Order.joined();
    for (final business in [_atelier, _kessler]) {
      expect(_stand(await o.sync(business)), (CounterpartSyncState.inSync, null));
    }
    await o.sellerSays(10);
    expect((await o.sync(_kessler)).state, CounterpartSyncState.pendingBuyer);
    expect((await o.sync(_kessler)).toAnswer, isNull);
    final asked = await o.sync(_atelier);
    final ask = asked.toAnswer!;
    expect((ask.number, ask.terms!.lines.single.quantity, ask.terms!.lines.single.match), (1, 10, '1'));
    expect((asked.mine.terms!.lines.single.quantity, asked.theirs!.terms!.lines.single.quantity), (12, 10));
    await o.shared.acceptChange(_atelier, ask, requestId: 'yes');
    await o.shared.acceptChange(_atelier, ask, requestId: 'yes');
    expect((o.purchase.lines.single.quantity, o.purchase.lines.single.unitPriceCents), (10, 650));
    final revision = o.purchase.revision;
    await o.shared.acceptChange(_atelier, ask, requestId: 'yes');
    expect(o.purchase.revision, revision, reason: 'the same answer again writes nothing');
    for (final business in [_atelier, _kessler]) {
      final sync = await o.sync(business);
      expect(_stand(sync), (CounterpartSyncState.inSync, null));
      expect(sync.asks, isEmpty);
      expect(sync.answered.single.applied, isTrue);
    }
  });

  test('a newer change takes the place of the one that waits, which is not accepted any more', () async {
    final o = await _Order.joined();
    await o.sellerSays(10);
    final older = (await o.sync(_atelier)).toAnswer!;
    await o.sellerSays(9);
    final now = await o.sync(_atelier);
    expect([for (final a in now.asks) (a.number, a.terms!.lines.single.quantity)], [(2, 9)]);
    await expectLater(
      o.shared.acceptChange(_atelier, older, requestId: o.request),
      _refused(DkCode.dkq20, 'stale'),
    );
    expect(o.purchase.lines.single.quantity, 12);
  });

  test('the same revision sent twice makes one change', () async {
    final o = await _Order.joined();
    await o.sellerSays(10);
    final sale = await o.sale();
    for (var i = 0; i < 2; i++) {
      await o.shared.propose(
        _kessler,
        CounterpartKind.salesOrder,
        sale.id,
        partnerId: _atelier,
        revision: sale.current!.revision,
        requestId: o.request,
      );
    }
    expect((await o.sync(_atelier)).asks.single.number, 1);
  });

  test('an order that says nothing new is answered already', () async {
    final o = await _Order.joined();
    o.buyer();
    await expectLater(
      o.shared.propose(
        _atelier,
        CounterpartKind.purchaseOrder,
        o.purchaseId,
        partnerId: _kessler,
        revision: o.purchase.revision,
        requestId: o.request,
      ),
      _refused(DkCode.dkq20, 'answered'),
    );
  });

  test('a change refused with a reason leaves the two different, and the sender reads the reason', () async {
    final o = await _Order.joined();
    await o.sellerSays(10);
    final ask = (await o.sync(_atelier)).toAnswer!;
    await expectLater(
      o.shared.refuseChange(_atelier, ask, reason: ' ', requestId: 'no'),
      _refused(DkCode.dkq06, 'reason'),
    );
    await o.shared.refuseChange(_atelier, ask, reason: 'We need all twelve', requestId: 'no');
    final sent = await o.sync(_kessler);
    expect(_stand(sent), (CounterpartSyncState.diverged, CounterpartSyncReason.terms));
    expect((sent.answered.single.applied, sent.answered.single.reason), (false, 'We need all twelve'));
    expect(o.purchase.lines.single.quantity, 12);
    o.buyer();
    await expectLater(o.shared.acceptChange(_atelier, ask, requestId: o.request), _refused(DkCode.dkq20, 'answered'));
  });

  test('the buyer takes the terms of the seller as it read them, and only those', () async {
    final o = await _Order.joined();
    await o.sellerSays(10);
    await o.shared.refuseChange(_atelier, (await o.sync(_atelier)).toAnswer!, reason: 'No', requestId: o.request);
    final read = (await o.sync(_atelier)).theirs!.digest;
    await expectLater(
      o.shared.takeTheirs(_atelier, o.id, digest: 'another', requestId: o.request),
      _refused(DkCode.dkq20, 'stale'),
    );
    await o.shared.takeTheirs(_atelier, o.id, digest: read, requestId: 'take');
    await o.shared.takeTheirs(_atelier, o.id, digest: read, requestId: 'take');
    expect(o.purchase.lines.single.quantity, 10);
    expect((await o.sync(_kessler)).state, CounterpartSyncState.inSync);
  });

  test('the buyer sends its own: the seller takes it into a draft, and its confirmation makes the two equal', () async {
    final o = await _Order.joined();
    await o.sellerSays(10);
    await o.shared.refuseChange(_atelier, (await o.sync(_atelier)).toAnswer!, reason: 'No', requestId: o.request);
    await o.shared.sendMine(_atelier, o.id, requestId: 'send');
    await o.shared.sendMine(_atelier, o.id, requestId: 'send');
    final asked = await o.sync(_kessler);
    expect((asked.state, asked.asks.single.terms!.lines.single.quantity), (CounterpartSyncState.pendingSeller, 12));
    await o.shared.acceptChange(_kessler, asked.toAnswer!, requestId: o.request);
    final sale = await o.sale();
    expect((sale.current!.lines.single.quantity, sale.draft!.lines.single.quantity), ('10', '12'));
    expect((await o.sync(_atelier)).asks.single.agreedAt, isNotNull);
    await o.confirm();
    for (final business in [_atelier, _kessler]) {
      expect(_stand(await o.sync(business)), (CounterpartSyncState.inSync, null));
    }
  });

  test('a wish waits, becomes a draft of the seller, and is written into the order when that is confirmed', () async {
    final o = await _Order.joined();
    await o.wish(15, as: 'wish');
    await o.wish(15, as: 'wish');
    expect(o.purchase.lines.single.quantity, 12, reason: 'the order stays as it was sent');
    final ask = (await o.sync(_kessler)).toAnswer!;
    expect(ask.number, 1);
    await o.shared.acceptChange(_kessler, ask, requestId: o.request);
    await o.confirm();
    expect(o.purchase.lines.single.quantity, 15);
    expect((await o.sync(_atelier)).state, CounterpartSyncState.inSync);
  });

  test('a wish that equals the order takes back the one that waits, and an old revision is refused', () async {
    final o = await _Order.joined();
    await o.wish(15);
    await o.wish(12);
    expect((await o.sync(_atelier)).asks, isEmpty);
    await expectLater(
      o.shared.wish(_atelier, o.id, revision: 0, lines: const [], wantedOn: null, requestId: o.request),
      _refused(DkCode.dkq20, 'stale'),
    );
  });

  test('a wish below what arrived is refused at its line, and so is a change the order cannot take', () async {
    final o = await _Order.joined();
    await o.arrive(8);
    await expectLater(o.wish(7), _refused(DkCode.dkq19, 'line_1_received'));
    await o.wish(8);
    await o.wish(12);
    await o.sellerSays(5);
    final ask = (await o.sync(_atelier)).toAnswer!;
    await o.shared.acceptChange(_atelier, ask, requestId: o.request);
    final sync = await o.sync(_atelier);
    expect((_stand(sync), sync.lineNo), ((CounterpartSyncState.diverged, CounterpartSyncReason.received), 1));
    final told = await o.sync(_kessler);
    expect((told.reason, told.lineNo, told.bill), (CounterpartSyncReason.received, null, ''));
    expect(o.purchase.lines.single.quantity, 12);
  });

  test('a wish below what a bill charges names the bill, which only the buyer reads when a change is held by it', () async {
    final o = await _Order.joined();
    o.bill('KC-77');
    await expectLater(o.wish(11), _refused(DkCode.dkq19, 'line_1_billed:KC-77'));
    await o.wish(13);
    expect((await o.sync(_atelier)).asks.single.terms!.lines.single.quantity, 13, reason: 'more may be asked for');
    await o.wish(12);
    await o.sellerSays(10);
    await o.shared.acceptChange(_atelier, (await o.sync(_atelier)).toAnswer!, requestId: o.request);
    final own = await o.sync(_atelier);
    expect(_stand(own), (CounterpartSyncState.diverged, CounterpartSyncReason.billed));
    expect((own.lineNo, own.bill), (1, 'KC-77'));
    final told = await o.sync(_kessler);
    expect((told.reason, told.lineNo, told.bill), (CounterpartSyncReason.billed, null, ''));
    expect(o.purchase.lines.single.quantity, 12);
  });

  test('a wish is not taken where the seller has let its order go, and waits on', () async {
    final o = await _Order.sent();
    o.seller();
    await o.shared.accept(_kessler, o.id, version: 1, requestId: o.request);
    final draft = await o.sale();
    await o.wish(15);
    final ask = (await o.sync(_kessler)).toAnswer!;
    await o.sales.discardDraft(_kessler, draft.id);
    await expectLater(o.shared.acceptChange(_kessler, ask, requestId: o.request), _refused(DkCode.dkq20, 'no_order'));
    expect((await o.sync(_kessler)).toAnswer!.id, ask.id);
  });

  test('the buyer closes the rest: the seller is asked for what arrived, and its confirmation makes the two equal', () async {
    final o = await _Order.joined();
    await o.arrive(8);
    await o.purchases.closeRest(_atelier, o.purchaseId, o.purchase.revision, 'Eight are enough', o.request);
    final ask = (await o.sync(_kessler)).toAnswer!;
    expect((ask.kind, ask.reason, ask.terms!.lines.single.quantity), (
      CounterpartAskKind.revise,
      'Eight are enough',
      8,
    ));
    await o.shared.acceptChange(_kessler, ask, requestId: o.request);
    await o.confirm();
    expect((await o.sale()).current!.lines.single.quantity, '8');
    expect(o.purchase.state, PurchaseOrderState.closed);
    for (final business in [_atelier, _kessler]) {
      expect(_stand(await o.sync(business)), (CounterpartSyncState.inSync, null));
    }
  });

  test('the seller closes the rest: the buyer is asked for what was delivered, and its order takes it', () async {
    final o = await _Order.joined();
    // the goods leave Kessler Conseil by its deliveries, of which this order has had eight pieces
    var sale = await o.sale();
    await o.sales.amend(_kessler, sale.id);
    sale = await o.sale();
    await o.sales.saveDraft(
      _kessler,
      orderId: sale.id,
      expectedVersion: sale.draft!.draftVersion,
      input: OrderDraftInput(
        subjectId: sale.subjectId,
        orderedOn: sale.draft!.orderedOn,
        requestedOn: sale.draft!.requestedOn,
        lines: [
          for (final l in sale.draft!.lines)
            StandaloneLine(
              lineId: l.lineId,
              description: l.description,
              quantity: l.quantity,
              unitCode: l.unitCode,
              unitLabel: l.unitLabel,
              unitPrice: l.unitPrice,
              supply: 'goods',
              itemId: 'item-board',
            ),
        ],
      ),
    );
    await o.confirm();
    sale = await o.sale();
    final line = sale.current!.lines.single.lineId!;
    o.sales
      ..goodsLeaveWithInvoice = (() => false)
      ..deliveredOf = (id, _) => {if (id == sale.id) line: ExactQuantity.parse('8')};
    await o.sales.closeRest(
      _kessler,
      sale.id,
      revision: sale.current!.revision,
      reason: 'No more boards this year',
      requestId: o.request,
    );
    final ask = (await o.sync(_atelier)).toAnswer!;
    expect((ask.kind, ask.reason, ask.terms!.lines.single.quantity), (
      CounterpartAskKind.revise,
      'No more boards this year',
      8,
    ));
    await o.shared.acceptChange(_atelier, ask, requestId: o.request);
    expect(o.purchase.lines.single.quantity, 8);
    for (final business in [_atelier, _kessler]) {
      expect(_stand(await o.sync(business)), (CounterpartSyncState.inSync, null));
    }
  });

  test('the sales order made from an accepted quote follows the order of the buyer from then on', () async {
    final o = await _Order.quoted();
    final seen = await o.at(_kessler);
    expect(seen.documents.keys, containsAll([CounterpartKind.quote, CounterpartKind.salesOrder]));
    expect(_stand(seen.sync!), (CounterpartSyncState.inSync, null));
    await o.sellerSays(40);
    final ask = (await o.sync(_atelier)).toAnswer!;
    expect([for (final l in ask.terms!.lines) (l.quantity, l.match)], [(40, '1'), (40, '2')]);
    await o.shared.acceptChange(_atelier, ask, requestId: o.request);
    expect([for (final l in o.purchase.lines) l.quantity], [40, 40]);
    for (final business in [_atelier, _kessler]) {
      expect(_stand(await o.sync(business)), (CounterpartSyncState.inSync, null));
    }
  });

  test('an open draft of the seller is confirmed or discarded before a change is taken into it', () async {
    final o = await _Order.joined();
    await o.wish(15);
    final ask = (await o.sync(_kessler)).toAnswer!;
    await o.sales.amend(_kessler, (await o.sale()).id);
    await expectLater(o.shared.acceptChange(_kessler, ask, requestId: o.request), _refused(DkCode.dkq20, 'draft_open'));
    expect((await o.sync(_kessler)).toAnswer!.id, ask.id, reason: 'it waits on');
  });

  test('a cancellation is asked of the other side, which follows with its own command', () async {
    final o = await _Order.joined();
    await o.sales.cancel(_kessler, (await o.sale()).id, reason: 'Out of stock');
    final ask = (await o.sync(_atelier)).toAnswer!;
    expect((ask.kind, ask.reason), (CounterpartAskKind.cancel, 'Out of stock'));
    await o.shared.acceptChange(_atelier, ask, requestId: o.request);
    expect((o.purchase.state, o.purchase.cancelReason), (PurchaseOrderState.cancelled, 'Out of stock'));
    expect((await o.sync(_kessler)).state, CounterpartSyncState.inSync);
  });

  test('a cancellation of the buyer cancels the order of the seller', () async {
    final o = await _Order.joined();
    o.buyer();
    await o.purchases.cancel(_atelier, o.purchaseId, o.purchase.revision, 'Not needed', o.request);
    expect((await o.sync(_atelier)).state, CounterpartSyncState.pendingSeller);
    await o.shared.acceptChange(_kessler, (await o.sync(_kessler)).toAnswer!, requestId: o.request);
    expect((await o.sale()).status, OrderStatus.cancelled);
    expect((await o.sync(_atelier)).state, CounterpartSyncState.inSync);
  });

  test('without the right there nobody accepts for a business', () async {
    final o = await _Order.sent();
    await expectLater(
      o.shared.accept(_kessler, o.id, version: 1, requestId: o.request),
      _refused(DkCode.dkn01),
    );
  });

  test('what a sender without a right at the other business sends is taken over there, marked for that side alone', () async {
    final o = await _Order.sent(before: (o) => o.automatic(_kessler));
    final (mine, theirs) = (await o.at(_kessler), await o.at(_atelier));
    expect((mine.state, mine.automatic, theirs.automatic), (CounterpartState.linked, true, false));
    await o.confirm();
    await o.wish(15);
    final (taken, asked) = ((await o.sync(_kessler)).asks.single, (await o.sync(_atelier)).asks.single);
    expect((taken.automatic, asked.automatic, taken.agreedAt != null), (true, false, true));
    expect((await o.sale()).draft!.lines.single.quantity, '15');
    await o.confirm();
    expect(o.purchase.lines.single.quantity, 15);
  });

  test('the pair of the Demo has 5 percent: a small change goes through and says so, a large one waits with its reason', () async {
    final o = await _Order.joined(before: (o) => o.automatic(_atelier, limit: null));
    await o.sellerSays(12.5);
    expect(o.purchase.lines.single.quantity, 12.5);
    final taken = (await o.sync(_atelier)).answered.single;
    expect((taken.automatic, taken.weighed?.limit.percentTenths, taken.weighed?.asks), (true, 50, null));
    await o.sellerSays(15);
    expect(o.purchase.lines.single.quantity, 12.5);
    final asked = (await o.sync(_atelier)).toAnswer!;
    expect((asked.weighed?.asks, asked.weighed?.limit.percentTenths), (LimitReason.total, 50));
    expect((await o.sync(_kessler)).asks.single.weighed, isNull, reason: 'the other side does not read the limit');
  });

  test('the buyer takes over a change by itself, and what its order cannot take waits for a person', () async {
    final o = await _Order.joined(before: (o) => o.automatic(_atelier));
    await o.sellerSays(10);
    expect(o.purchase.lines.single.quantity, 10);
    expect(((await o.sync(_atelier)).answered.single.automatic, (await o.sync(_kessler)).answered.single.automatic), (
      true,
      false,
    ));
    o.buyer();
    await o.arrive(8);
    await o.sellerSays(5);
    final waits = await o.sync(_atelier);
    expect((waits.state, waits.toAnswer!.automatic), (CounterpartSyncState.pendingBuyer, false));
    await o.sales.cancel(_kessler, (await o.sale()).id, reason: 'Stopped');
    expect(o.purchase.state, PurchaseOrderState.partlyReceived);
    expect((await o.sync(_atelier)).toAnswer!.kind, CounterpartAskKind.cancel);
  });

  test('a quote waits for a person, also where all else is taken over', () async {
    final o = await _Order.joined(before: (o) => o.automatic(_atelier));
    o.seller();
    final quotes = o.fixture.stores.at(DemoSpaceKey.freelancer).customerQuotes;
    final quote = (await quotes.quotes(_kessler)).first;
    final draft = await quotes.amend(_kessler, quote.id);
    await quotes.send(_kessler, quote.id, revision: draft.revision, version: draft.version);
    await o.shared.propose(
      _kessler,
      CounterpartKind.quote,
      quote.id,
      partnerId: _atelier,
      revision: draft.revision,
      requestId: o.request,
    );
    o.buyer();
    final read = (await o.shared.of(_atelier))!.firstWhere((c) => c.origin == CounterpartKind.quote);
    expect((read.state, read.canAnswer), (CounterpartState.proposed, true));
  });

  test('an ended link shows nothing of the other side and takes no answer', () async {
    final o = await _Order.joined();
    await o.sellerSays(10);
    final ask = (await o.sync(_atelier)).toAnswer!;
    o.seller();
    final links = demoBillingPartyLinks(o.fixture);
    await links.revoke((await links.linksOf(_kessler)).firstWhere((l) => l.targetWorkspaceId == _atelier).id);
    for (final business in [_atelier, _kessler]) {
      final sync = await o.sync(business);
      expect(sync.mine.terms, isNotNull);
      expect(sync.theirs, isNull);
      expect(sync.toAnswer, isNull);
    }
    o.buyer();
    await expectLater(o.shared.acceptChange(_atelier, ask, requestId: o.request), _refused(DkCode.dkq22, 'no_link'));
    await expectLater(o.shared.sendMine(_atelier, o.id, requestId: o.request), _refused(DkCode.dkq22, 'no_link'));
  });
}
