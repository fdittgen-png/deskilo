// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the Demo's customer quotes, through its own composition: the
// head lists a sent quote (EUR 144.00, one reference taken) and a draft that has
// its number (#4996: taken when it was created) and no amounts; sending the draft
// keeps that number and freezes its amounts; an amendment is another revision; another
// space starts with none.
//
// #4855 -- the business (France) has "Reverse charge for EU businesses" on: a quote to Nordlicht GmbH, a business in
// Germany, charges no tax and is reverse-charged, and so is the invoice it becomes; with the switch off it is taxed.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show uncl5305ReverseCharge;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _nordlicht = 'demo-customer-nordlicht';

const _workshop = StandaloneLine(
  description: 'Workshop day',
  quantity: '1',
  unitCode: 'day',
  unitLabel: 'd',
  unEceCode: 'DAY',
  unitPrice: '650',
);

void main() {
  late DemoFixture fixture;
  late ProviderContainer container;

  setUp(() {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))
      ..listen(currentWorkspaceProvider, (_, _) {});
  });
  tearDown(() => container.dispose());

  test('the head lists a sent quote and a numbered draft; sending the draft keeps '
      'its number and freezes its amounts; an amendment is a revision',
      () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    final quotes = await container.read(customerQuoteRepositoryProvider).quotes(id);
    final sent = quotes.singleWhere((q) => q.status == QuoteStatus.sent);
    // the other draft is for goods that go abroad, and asks who sends them
    final draft = quotes.singleWhere((q) => q.status == QuoteStatus.draft && q.subjectId != _nordlicht);
    // #4996 -- numbered from the head's own quotation series, as its series page shows it
    expect(sent.reference, matches(RegExp(r'^QUO-\d{4}-\d{4}$')));
    // 1.5 h at 80.00 net with the Demo seller's 20 % VAT
    expect(sent.current!.totals!.totalCents, 14400);
    expect(draft.reference, matches(RegExp(r'^QUO-\d{4}-\d{4}$')));
    expect(quotes.where((q) => q.reference == draft.reference), hasLength(1));
    expect(draft.draft!.totals, isNull);

    final commands = container.read(customerQuoteCommandProvider);
    final sentNow = await commands.send(
      id,
      draft.id,
      revision: draft.draft!.revision,
      version: draft.draft!.draftVersion,
    );
    // #4996 the number is taken at creation: sending keeps the draft's own number
    expect((sentNow as CommandDone<QuoteSent>).value.reference, draft.reference);
    final after = await container.read(customerQuoteRepositoryProvider).quote(id, draft.id);
    expect(after.current!.totals!.totalCents, 78000);

    final amended = await commands.amend(id, sent.id);
    expect((amended as CommandDone<QuoteSaved>).value.revision, 2);
    final again = await container.read(customerQuoteRepositoryProvider).quote(id, sent.id);
    expect(again.revisions.length, 2);
    // the first revision is untouched and still frozen
    expect(again.revisions.first.totals!.totalCents, 14400);
  });

  test('another space starts with none: each space reads its own quotes',
      () async {
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(demoSecondSpaceId);
    final other = await container.read(currentWorkspaceProvider.future);
    expect(other?.id, demoSecondSpaceId);
    expect(await container.read(customerQuoteRepositoryProvider).quotes(other!.id), isEmpty);
  });

  test('the head\'s accepted quote is previewed and invoiced once; the same '
      'quote answers the same invoice whatever the request', () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    final quotes = await container.read(customerQuoteRepositoryProvider).quotes(id);
    // the accepted quote that waits for its invoice; the others became an order or have a deposit
    final accepted = quotes.singleWhere(
      (q) => q.status == QuoteStatus.accepted && q.order == null && q.deposit == null,
    );
    expect(accepted.decision!.accepted, isTrue);
    final commands = container.read(customerQuoteCommandProvider);
    final today = DateTime(2026, 11, 21);
    final prep = await commands.prepareConversion(
      id,
      accepted.id,
      serviceDate: today,
      dueOn: today.add(const Duration(days: 14)),
    );
    final preview = (prep as CommandDone<QuoteConversionPrep>).value;
    expect(preview.issuable, isTrue);
    expect(preview.contextChanged, isFalse);
    expect(preview.wouldBeTotalCents, preview.acceptedTotalCents);
    final first = await commands.convert(
      id,
      accepted.id,
      draftRevision: preview.draftRevision,
      requestId: 'request-one',
    );
    final other = await commands.convert(
      id,
      accepted.id,
      draftRevision: preview.draftRevision,
      requestId: 'request-two',
    );
    expect((first as CommandDone<QuoteConverted>).value.replayed, isFalse);
    expect((other as CommandDone<QuoteConverted>).value.invoiceId, first.value.invoiceId);
    expect(other.value.replayed, isTrue);
    final after = await container.read(customerQuoteRepositoryProvider).quote(id, accepted.id);
    expect(after.status, QuoteStatus.converted);
    expect(after.invoiceId, first.value.invoiceId);
  });

  test('#4623 SO2 the head\'s quote that became an order names it, the order names the quote, and the quote is '
      'invoiced from its order only', () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    final quotes = await container.read(customerQuoteRepositoryProvider).quotes(id);
    final withOrder = quotes.singleWhere((q) => q.order != null);
    expect(withOrder.status, QuoteStatus.accepted);
    expect(withOrder.invoicedFromOrder, isTrue);
    final order = await container.read(customerOrderRepositoryProvider).orderById(id, withOrder.order!.id);
    expect(order.status, OrderStatus.confirmed);
    expect((order.originQuoteId, order.originQuoteReference), (withOrder.id, withOrder.reference));
    expect(order.reference, withOrder.order!.reference);
    final again = await container.read(customerOrderRepositoryProvider).fromQuote(id, withOrder.id);
    expect((again.orderId, again.replayed), (order.id, true));
  });

  test('#4623 SO3 the head\'s order from a quote is invoiced once, and its quote is converted by the same invoice',
      () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    final quote = (await container.read(customerQuoteRepositoryProvider).quotes(id)).singleWhere((q) => q.order != null);
    final orders = container.read(customerOrderRepositoryProvider);
    final prep = await orders.prepareInvoice(id, quote.order!.id, serviceDate: DateTime(2026, 12, 4), dueOn: DateTime(2026, 12, 31));
    expect(prep.missing, isEmpty);
    final first = await orders.invoice(id, quote.order!.id, draftRevision: prep.draftRevision, requestId: 'r-1');
    final again = await orders.invoice(id, quote.order!.id, draftRevision: prep.draftRevision, requestId: 'r-2');
    expect((again.invoiceId, again.replayed), (first.invoiceId, true));
    expect((await orders.orderById(id, quote.order!.id)).status, OrderStatus.invoiced);
    final after = await container.read(customerQuoteRepositoryProvider).quote(id, quote.id);
    expect((after.status, after.invoiceId), (QuoteStatus.converted, first.invoiceId));
  });

  test('#4623 SO5 four of the telephone order\'s six mugs left the store on the Thursday of its week, delivered from the order',
      () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    final telephone = (await container.read(customerOrderRepositoryProvider).orders(id)).orders.singleWhere(
      (o) => o.originQuoteId == null && o.status == OrderStatus.confirmed && o.reference == 'ORD-${o.current!.orderedOn.year}-0001',
    );
    // its goods go to the customer's warehouse, not to the address it is billed at
    final handover = telephone.current!.header.handover;
    final customer = (await container.read(billingCustomerRepositoryProvider).fetch(id))
        .singleWhere((c) => c.subjectId == telephone.subjectId);
    expect(handover.mode, DeliveryMode.delivered);
    expect(handover.delivery?.draft.street, isNot(anyOf(isNull, isEmpty, customer.draft.street)));
    final port = container.read(goodsDeliveryPortProvider);
    var made = const <GoodsDelivery>[];
    // the stock kit seeds the delivery when it is first read
    for (var i = 0; i < 200 && made.isEmpty; i++) {
      made = await port.deliveries(id, GoodsDeliverySource.order, telephone.id);
      if (made.isEmpty) await Future<void>.delayed(Duration.zero);
    }
    expect(made, hasLength(1));
    expect(made.single.lines.values.single.text, '4');
    // the space's features are read before its orders say what is left
    container.listen(goodsOnDeliveryProvider, (_, _) {});
    for (var i = 0; i < 200 && !container.read(goodsOnDeliveryProvider); i++) {
      await Future<void>.delayed(Duration.zero);
    }
    // the customer is in a group; the order says it was delivered in part and what is left
    final after = await container.read(customerOrderRepositoryProvider).orderById(id, telephone.id);
    expect(after.delivery!.state, OrderDeliveryState.partial);
    expect([for (final l in after.delivery!.lines) l.left.text], ['1', '1']);
    // one mug goes to the customer's own address: a delivery keeps where it went, and one to both is refused
    final to = lineDestinations(handover, telephone.current!.lines);
    expect([for (final l in after.delivery!.lines) to[l.lineId]?.draft.street], [
      handover.delivery?.draft.street,
      customer.draft.street,
    ]);
    expect(made.single.handover.delivery?.place, handover.delivery?.place);
    await expectLater(
      port.deliver(
        id,
        GoodsDeliverySource.order,
        telephone.id,
        lines: {for (final l in after.delivery!.lines) l.lineId: l.left},
        requestId: 'both-addresses',
      ),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkj07)),
    );
    expect((await container.read(customerOrderRepositoryProvider).backlog(id)).map((l) => l.orderId), contains(telephone.id));
    final at = made.single.deliveredAt;
    final monday = telephone.current!.orderedOn;
    expect(at.weekday == DateTime.thursday || at.difference(monday).inDays < 3, isTrue,
        reason: 'on the Thursday after the Monday it was ordered, or today when Thursday is still to come');
  });

  /// Turns the business's switch for EU businesses [on] or off.
  void reverseCharge(String workspaceId, {required bool on}) {
    final business = fixture.space(DemoSpaceKey.home).workspaces;
    final i = business.workspaces.indexWhere((w) => w.id == workspaceId);
    business.workspaces[i] = business.workspaces[i].copyWith(
      invoiceLegal: {...business.workspaces[i].invoiceLegal, 'reverse_charge': on},
    );
  }

  /// Sends a new quote for one workshop day to Nordlicht and reads it back.
  Future<CustomerQuote> sendToNordlicht(String id) async {
    final quotes = container.read(customerQuoteRepositoryProvider);
    final saved = await quotes.saveDraft(
      id,
      input: const QuoteDraftInput(subjectId: _nordlicht, lines: [_workshop]),
    );
    await quotes.send(id, saved.quoteId, revision: saved.revision, version: saved.version);
    return quotes.quote(id, saved.quoteId);
  }

  test('#4996 a new quote and a new order take the number their series page previewed, and the series moves on',
      () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    final numbering = container.read(documentNumberingProvider);
    final quoteNumber = await numbering.previewDocumentNumber(id, 'quote');
    final quotes = container.read(customerQuoteRepositoryProvider);
    final saved = await quotes.saveDraft(id, input: const QuoteDraftInput(subjectId: _nordlicht, lines: [_workshop]));
    expect((await quotes.quote(id, saved.quoteId)).reference, quoteNumber);
    expect(await numbering.previewDocumentNumber(id, 'quote'), isNot(quoteNumber));

    final orderNumber = await numbering.previewDocumentNumber(id, 'order');
    final orders = container.read(customerOrderRepositoryProvider);
    final order = await orders.saveDraft(id, input: const OrderDraftInput(subjectId: _nordlicht, lines: [_workshop]));
    expect((await orders.orderById(id, order.orderId)).reference, orderNumber);
  });

  test('switch on: a quote sent to a business in another member state charges no tax and is reverse-charged',
      () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    final sent = await sendToNordlicht(id);
    expect(sent.current!.totals!.totalCents, 65000);
    expect(sent.current!.frozen.single.vatPercent, 0);
    expect(sent.current!.frozen.single.vatCategory, uncl5305ReverseCharge);
  });

  test('switch off: the same quote is taxed at the business\'s rate', () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    reverseCharge(id, on: false);
    final sent = await sendToNordlicht(id);
    expect(sent.current!.totals!.totalCents, 78000);
    expect(sent.current!.frozen.single.vatCategory, isNot(uncl5305ReverseCharge));
  });

  test('the seeded accepted quote to Nordlicht and the invoice it becomes carry no tax and say reverse charge',
      () async {
    final id = (await container.read(currentWorkspaceProvider.future))!.id;
    final quotes = await container.read(customerQuoteRepositoryProvider).quotes(id);
    final accepted = quotes.singleWhere((q) => q.subjectId == _nordlicht && q.status == QuoteStatus.accepted);
    expect(accepted.current!.totals!.totalCents, 65000);
    final commands = container.read(customerQuoteCommandProvider);
    final today = DateTime(2026, 11, 21);
    final prep = await commands.prepareConversion(
      id,
      accepted.id,
      serviceDate: today,
      dueOn: today.add(const Duration(days: 14)),
    );
    final preview = (prep as CommandDone<QuoteConversionPrep>).value;
    expect(preview.wouldBeTotalCents, 65000);
    expect(preview.contextChanged, isFalse);
    final converted = await commands.convert(
      id,
      accepted.id,
      draftRevision: preview.draftRevision,
      requestId: 'reverse-charge-4855',
    );
    final invoiceId = (converted as CommandDone<QuoteConverted>).value.invoiceId;
    final invoice = fixture.space(DemoSpaceKey.home).money.invoices.singleWhere((i) => i.id == invoiceId);
    expect(invoice.totalCents, 65000);
    expect(invoice.isReverseCharged, isTrue);
    expect(invoice.vatTotals.single.vatCents, 0);
  });
}
