// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's orders between two servers: a visitor finds one in each state, and every step works on the purchase orders and
// the sales orders of the visit as it does on a server.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_remote_link_seed.dart';
import 'package:deskilo/core/demo/seed/demo_remote_order_seed.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/line_variant.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/remote_link.dart';
import 'package:deskilo/features/money/domain/remote_order.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  late DemoFixture fixture;
  late FakeRemoteOrders remote;
  late FakePurchaseOrderRepository purchases;
  late FakeCustomerOrderRepository sales;

  setUp(() {
    fixture = DemoFixture.build();
    remote = demoRemoteOrders(fixture)
      ..itemHere = (id) => demoRemoteItem(id, names: const {'cup': 'Cup', 'tray': 'Tray'}, variants: Future.value(
          id == 'cup' ? const [LineVariant(id: 'grey', label: 'grey')] : const <LineVariant>[]));
    purchases = fixture.stores.at(DemoSpaceKey.home).orders;
    sales = demoCustomerOrders(fixture, DemoSpaceKey.home);
  });

  /// The orders the reference business reads.
  Future<List<RemoteOrder>> read() => remote.of(demoFirstSpaceId);

  /// The order of the buyer's side in [state].
  Future<RemoteOrder> bought(RemoteOrderState state) async => (await read()).singleWhere((o) => o.side == RemoteSide.buyer && o.state == state);

  /// The order Atelier Lumi sent.
  Future<RemoteOrder> asked() async => (await read()).singleWhere((o) => o.side == RemoteSide.seller);

  /// A refusal with [code].
  Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

  test('one order of each state stands on both sides, each at its document, and the other businesses have none', () async {
    final all = await read();
    expect({for (final o in all) if (o.side == RemoteSide.buyer) o.state}, {
      RemoteOrderState.sending, RemoteOrderState.received, RemoteOrderState.confirmed, RemoteOrderState.declined, RemoteOrderState.check,
    });
    for (final o in all.where((o) => o.side == RemoteSide.buyer)) {
      final order = purchases.orders.byId(o.documentId)!;
      expect(order.supplierId, demoConnectedSupplierId);
      expect(order.state == PurchaseOrderState.draft, o.state == RemoteOrderState.declined);
    }
    expect((await bought(RemoteOrderState.confirmed)).chosenLines, hasLength(1));
    final open = await asked();
    expect(open.openLines.single.description, demoOpenRemoteLine);
    expect((await sales.orderById(demoFirstSpaceId, open.documentId!)).status, OrderStatus.draft);
    expect(await remote.of(demoFreelancerSpaceId), isEmpty);
  });

  test('the buyer takes an order back, sends the declined one again, and clears up the one to look at', () async {
    final going = (await bought(RemoteOrderState.sending)).documentId!;
    await remote.withdraw(going);
    expect(purchases.orders.byId(going)!.state, PurchaseOrderState.draft);

    final back = (await bought(RemoteOrderState.declined)).documentId!;
    await remote.send(back, 'again');
    await remote.send(back, 'again');
    expect(purchases.orders.byId(back)!.state, PurchaseOrderState.sent);
    expect((await remote.of(demoFirstSpaceId, documentId: back)).map((o) => o.state), [RemoteOrderState.sending, RemoteOrderState.declined]);

    final check = await bought(RemoteOrderState.check);
    await remote.seen(check.id);
    expect((await bought(RemoteOrderState.check)).waitsForUs, isFalse);
  });

  test('without a connection that works nothing is sent', () async {
    final links = demoRemoteLinks(fixture, () => fixture.seededAt);
    await links.setState((await links.of(demoFirstSpaceId)).linkOf(demoConnectedSupplierId)!.id, RemoteLinkWish.paused);
    final back = (await bought(RemoteOrderState.declined)).documentId!;
    await expectLater(remote.send(back, 'paused'), refused(DkCode.dkr18));
    expect(purchases.orders.byId(back)!.state, PurchaseOrderState.draft);
  });

  test('the seller chooses an item and its variant for the open line, then confirms the sales order', () async {
    final open = await asked();
    final id = open.documentId!, line = open.openLines.single.id;
    await expectLater(remote.confirm(id, open.fingerprint, 'early'), refused(DkCode.dkr20));
    await expectLater(remote.choose(id, line, itemId: 'cup'), refused(DkCode.dkr23));
    await remote.choose(id, line, itemId: 'cup', variantId: 'grey');
    expect((await asked()).openLines, isEmpty);
    final written = (await sales.orderById(demoFirstSpaceId, id)).draft!.lines.singleWhere((l) => l.lineId == line);
    expect((written.itemId, written.variantId), ('cup', 'grey'));
    await remote.confirm(id, open.fingerprint, 'yes');
    expect((await asked()).state, RemoteOrderState.confirmed);
    expect((await sales.orderById(demoFirstSpaceId, id)).status, OrderStatus.confirmed);
  });

  test('a draft that says something else than was asked is not confirmed; declining takes it out of the list', () async {
    final open = await asked();
    final id = open.documentId!;
    await remote.choose(id, open.openLines.single.id);
    final draft = (await sales.orderById(demoFirstSpaceId, id)).draft!;
    await sales.saveDraft(
      demoFirstSpaceId,
      orderId: id,
      expectedVersion: draft.draftVersion,
      input: OrderDraftInput(subjectId: demoConnectedCustomerId, lines: [draft.lines.first.copyWith(quantity: '99'), draft.lines.last]),
    );
    await expectLater(remote.confirm(id, open.fingerprint, 'changed'), refused(DkCode.dkr21));
    await remote.decline(id, 'Sold out', 'no');
    final answered = await asked();
    expect((answered.state, answered.declinedBecause, answered.documentId), (RemoteOrderState.declined, 'Sold out', null));
    await expectLater(sales.orderById(demoFirstSpaceId, id), throwsA(isA<OrderRefusal>()));
  });
}
