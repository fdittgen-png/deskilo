// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo cancels a credit note as the server does: what went out again leaves the shelf, what stays here is open on its
// delivery again, a closed order opens for it, and what is credited and cancelled once more counts goods once.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/money/demo_goods_delivery.dart' show DemoGoodsDelivery;
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_with_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/real_async.dart';

const _ws = demoFirstSpaceId, _main = 'demo-place-main', _shelf = 'demo-place-shelf', _cable = 'demo-item-cable';

void main() {
  late DemoFixture fixture;
  late ProviderContainer container;
  late DemoStandaloneInvoiceCommands commands;
  late DemoStockLedger ledger;
  late FakeCustomerOrderRepository orders;
  late DemoGoodsDelivery port;
  late ExactQuantity opening;
  var requests = 0;

  setUp(() async {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(_ws);
    port = container.read(goodsDeliveryPortProvider) as DemoGoodsDelivery;
    commands = container.read(standaloneInvoiceCommandsProvider) as DemoStandaloneInvoiceCommands;
    ledger = commands.goods! as DemoStockLedger;
    orders = container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
    // an order reads whether deliveries are on once the business says so
    container.listen(customerOrderRepositoryProvider, (_, _) {});
    await untilReal(() async => !(orders.goodsLeaveWithInvoice?.call() ?? true), what: 'deliveries of their own');
    opening = ledger.balance(_cable, _main);
    expect(opening.text, '1969', reason: 'what the seed delivered and took back is done when the Demo opens');
  });

  /// How many metres of cable left the main store since the test began.
  String out() => (opening - ledger.balance(_cable, _main)).text;

  /// Metres of cable at list price, as an order or an invoice sells them.
  StandaloneLine cable(String quantity) =>
      commands.drafts.values.expand((d) => d.draft.lines).firstWhere((l) => l.itemId == _cable).copyWith(quantity: quantity);

  Invoice invoiceOf(String id) => fixture.space(DemoSpaceKey.home).money.invoices.singleWhere((i) => i.id == id);

  /// The line of [order] that sells the cable.
  String lineOf(String order) => orders.linesInForce(_ws, order).single.lineId!;

  /// Sends [metres] on [order].
  Future<void> send(String order, String metres) => port.deliver(
    _ws, GoodsDeliverySource.order, order, lines: {lineOf(order): ExactQuantity.parse(metres)}, requestId: 'send-${requests++}', //
  );

  /// What [order] still has to deliver.
  Future<String> open(String order) async {
    final made = await port.deliveries(_ws, GoodsDeliverySource.order, order);
    return deliverableLines(goodsLinesOfQuote(orders.linesInForce(_ws, order)), made).single.left.text;
  }

  /// Gives [metres] of [invoice] back by a credit note, to the main store or to [place].
  Future<String> credit(String invoice, String metres, {String place = _main}) async => (await commands.issueCreditNote(
    workspaceId: _ws,
    invoiceId: invoice,
    requestId: 'credit-${requests++}',
    lines: [(lineId: creditableLines(invoiceOf(invoice), fixture.space(DemoSpaceKey.home).money.invoices).single.lineId, quantity: metres)],
    reason: 'too many',
    goods: CreditNoteGoods(CreditGoodsTo.place, placeId: place),
  )).invoiceId;

  /// The question about the credit note [id].
  Future<List<GoodsOfCreditNote>> asked(String id) async =>
      (await container.read(creditNoteGoodsPortProvider).ofCreditNote(_ws, id))!;

  /// Cancels the credit note [id], with [where] as the answer for each of its lines, or none.
  Future<void> cancel(String id, CreditGoodsWhere? where) async => container.read(invoiceActionCommandsProvider).voidInvoice(
    id,
    requestId: 'void-${requests++}',
    creditGoods: where == null ? null : {for (final g in await asked(id)) g.lineId: where},
  );

  /// An order of [ordered] metres of which five were sent, its rest [closed] or not, invoiced.
  Future<({String order, String invoice})> sold({String ordered = '5', bool closed = false}) async {
    orders.seedConfirmed(_ws, subjectId: 'demo-customer-lumi', lines: [cable(ordered)], orderedOn: fixture.seededAt);
    final order = orders.owing(_ws).last.id;
    await send(order, '5');
    if (closed) await orders.closeRest(_ws, order, revision: 1, reason: 'no more needed', requestId: 'close');
    final now = fixture.space(DemoSpaceKey.home).money.clock();
    final prepared = await orders.prepareInvoice(_ws, order, serviceDate: now, dueOn: now);
    final issued = await orders.invoice(_ws, order, draftRevision: prepared.draftRevision, requestId: 'invoice');
    return (order: order, invoice: issued.invoiceId);
  }

  /// What the history of [order] says, the oldest first.
  Future<List<OrderEvent>> story(String order) async => (await orders.history(_ws, order)).events.reversed.toList();

  test('the question names what came in, where it lies, and that it can go again', () async {
    final s = await sold();
    final note = await credit(s.invoice, '2', place: _shelf);
    final g = (await asked(note)).single;
    expect((g.quantity, g.mayGoAgain, g.closedOrder), ('2', true, null));
    expect((g.name, g.place), (ledger.itemOf(_cable)!.name, ledger.core.places[_shelf]!.name));
    expect(await asked(s.invoice), isEmpty, reason: 'an invoice is no credit note');
  });

  group('a credit note on goods that were only partly delivered (#5910)', () {
    /// An order of six of which two were sent, invoiced whole.
    Future<({String order, String invoice})> partly() async {
      orders.seedConfirmed(_ws, subjectId: 'demo-customer-lumi', lines: [cable('6')], orderedOn: fixture.seededAt);
      final order = orders.owing(_ws).last.id;
      await send(order, '2');
      final now = fixture.space(DemoSpaceKey.home).money.clock();
      final prepared = await orders.prepareInvoice(_ws, order, serviceDate: now, dueOn: now);
      final issued = await orders.invoice(_ws, order, draftRevision: prepared.draftRevision, requestId: 'invoice');
      return (order: order, invoice: issued.invoiceId);
    }

    /// Metres credited before they left, as the page of [order] reads them.
    Future<String?> ahead(String order) async =>
        (await port.facts(_ws, GoodsDeliverySource.order, order)).credited[lineOf(order)]?.text;

    test('takes what never left first: nothing comes in, and as much less is left to send', () async {
      final s = await partly();
      await credit(s.invoice, '3');
      expect((out(), await ahead(s.order)), ('2', '3'));
      await send(s.order, '1');
      expect(out(), '3');
      await expectLater(send(s.order, '1'), throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkj03)));
    });

    test('takes the rest from what the customer has, and the whole order is done', () async {
      final s = await partly();
      await credit(s.invoice, '5');
      expect((out(), await ahead(s.order)), ('1', '4'));
      await expectLater(send(s.order, '1'), throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkj03)));
    });

    test('a cancelled credit note gives its pieces back to what is left to send', () async {
      final s = await partly();
      final note = await credit(s.invoice, '3');
      await cancel(note, null);
      expect((out(), await ahead(s.order)), ('2', null));
      await send(s.order, '4');
      expect(out(), '6');
    });
  });

  test('gone: the goods leave their place, and crediting anew brings them in once more', () async {
    final s = await sold();
    final note = await credit(s.invoice, '2');
    expect(out(), '3');
    await cancel(note, CreditGoodsWhere.gone);
    expect((out(), await open(s.order)), ('5', '0'));
    expect(await asked(note), isEmpty);

    final second = await credit(s.invoice, '2');
    expect(out(), '3');
    expect((await asked(second)).single.mayGoAgain, isTrue);
    await cancel(second, CreditGoodsWhere.here);
    expect((out(), await open(s.order)), ('3', '2'));
    await send(s.order, '2');
    expect((out(), await open(s.order)), ('5', '0'));
  });

  test('here: the stock stays, the goods are open on their delivery, and can be sent', () async {
    final s = await sold();
    await cancel(await credit(s.invoice, '2'), CreditGoodsWhere.here);
    expect((out(), await open(s.order)), ('3', '2'));
    await send(s.order, '2');
    expect((out(), await open(s.order)), ('5', '0'));
    final note = await credit(s.invoice, '2');
    expect(out(), '3', reason: 'what was sent again comes back like everything else');
    await cancel(note, CreditGoodsWhere.gone);
    expect((out(), await open(s.order)), ('5', '0'));
  });

  test('here, credited anew: nothing moves and the order has nothing open; that note cancelled opens it once more', () async {
    final s = await sold();
    await cancel(await credit(s.invoice, '2'), CreditGoodsWhere.here);
    final second = await credit(s.invoice, '2');
    expect((out(), await open(s.order)), ('3', '0'));
    expect(await asked(second), isEmpty, reason: 'it brought nothing in');
    await cancel(second, null);
    expect((out(), await open(s.order)), ('3', '2'));
  });

  test('goods that are no longer at their place are refused by name, and nothing is cancelled', () async {
    final s = await sold();
    final note = await credit(s.invoice, '2', place: _shelf);
    ledger.core.book(DemoStockPost(
      item: ledger.itemOf(_cable)!, quantity: ledger.balance(_cable, _shelf), from: _shelf, to: _main, reason: 'transfer', //
    ));
    final refusal = await cancel(note, CreditGoodsWhere.gone).then<Object?>((_) => null, onError: (Object e) => e);
    expect(refusal, isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dki04));
    expect(jsonDecode('${(refusal! as PostgrestException).details}'), {
      'reason': 'goods_not_there',
      'goods': ledger.itemOf(_cable)!.name,
      'place': ledger.core.places[_shelf]!.name,
    });
    expect(invoiceOf(note).isVoided, isFalse);
    expect(await asked(note), hasLength(1));
  });

  test('a closed order opens for what stays here, and its history and the feed say so', () async {
    final s = await sold(ordered: '9', closed: true);
    final note = await credit(s.invoice, '2');
    final number = (await orders.orderById(_ws, s.order)).reference;
    expect((await asked(note)).single.closedOrder, number);
    await cancel(note, CreditGoodsWhere.here);
    expect(await open(s.order), '2', reason: 'not the four that were closed');
    final told = await story(s.order);
    expect(told.map((e) => e.kind), containsAllInOrder([OrderEventKind.closed, OrderEventKind.reopened]));
    expect(told.firstWhere((e) => e.kind == OrderEventKind.closed).reason, 'no more needed');
    expect(told.last.invoiceNumber, invoiceOf(note).number);
    final event = fixture.space(DemoSpaceKey.home).events.events.last;
    expect((event.type, orderOpenedAgain(event.payload)), (EventType.invoiceVoid, (orderId: s.order, number: number)));
    await send(s.order, '2');
    expect(await open(s.order), '0');
  });

  test('a closed order stays closed when the goods went out again, or nobody answers', () async {
    final s = await sold(ordered: '9', closed: true);
    await cancel(await credit(s.invoice, '2'), CreditGoodsWhere.gone);
    await cancel(await credit(s.invoice, '1'), null);
    expect(out(), '4');
    expect((await story(s.order)).map((e) => e.kind), isNot(contains(OrderEventKind.reopened)));
  });

  test('an answer is complete and in the words of a credit note, and a note is cancelled once', () async {
    final s = await sold();
    final note = await credit(s.invoice, '2');
    final act = container.read(invoiceActionCommandsProvider);
    Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));
    await expectLater(act.voidInvoice(note, requestId: 'a', creditGoods: const {}), refused(DkCode.dki04));
    await expectLater(act.voidInvoice(note, requestId: 'b', goods: const {'x': GoodsWhere.back}), refused(DkCode.dki04));
    final line = (await asked(note)).single.lineId;
    await act.voidInvoice(note, requestId: 'c', creditGoods: {line: CreditGoodsWhere.gone});
    await act.voidInvoice(note, requestId: 'c', creditGoods: {line: CreditGoodsWhere.gone});
    expect(out(), '5', reason: 'the same request moves nothing twice');
    await expectLater(act.voidInvoice(note, requestId: 'd', creditGoods: {line: CreditGoodsWhere.gone}), refused(DkCode.dki03));
    expect(out(), '5');
  });

  test('goods that left with the invoice itself stay without being open anywhere', () async {
    commands.goodsOnDelivery = () => false;
    final saved = await commands.saveDraft(
      workspaceId: _ws,
      draft: StandaloneDraft(
        subjectMemberId: 'member-2',
        serviceDate: DateTime(2026, 11, 2),
        dueOn: DateTime(2026, 11, 15),
        lines: [cable('3').withLineId('line-cable')],
      ),
    );
    final invoice = (await commands.issue(workspaceId: _ws, draftId: saved.draftId, revision: saved.revision, requestId: 'i')).invoiceId;
    final note = await credit(invoice, '1');
    expect((await asked(note)).single.mayGoAgain, isFalse);
    await cancel(note, CreditGoodsWhere.here);
    expect(out(), '2');
    await credit(invoice, '1');
    expect(out(), '2', reason: 'they lie here already');
  });
}
