// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money for a confirmed order in the Demo: a payment enters the ledger and gets its deposit invoice with its confirmation,
// and the final invoice takes every deposit off -- the figures and the refusals of supabase/tests/database/927.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/money/demo_credit_moves.dart';
import 'package:deskilo/core/demo/data/quotes/demo_quote_deposits.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/domain/quote_deposit.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Matches the refusal [kind] of an order that names [missing].
Matcher _refused(OrderRefusalKind kind, [Object? missing]) => throwsA(
  isA<OrderRefusal>()
      .having((r) => r.kind, 'kind', kind)
      .having((r) => r.missing, 'missing', missing ?? anything),
);

void main() {
  const home = demoFirstSpaceId;
  late ProviderContainer container;
  late FakeCustomerOrderRepository orders;
  late DemoMoney money;
  late String customer;
  var request = 0;

  setUp(() async {
    final fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    orders = container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
    money = fixture.space(DemoSpaceKey.home).money;
    // the owner who records a payment may confirm it too
    money.eventRepository!.policies
      ..removeWhere((p) => p.eventType == 'payment')
      ..add(ValidationPolicy.defaults(home, 'payment').copyWith(ownerMaySelfValidate: true));
    // a customer at home: the newest order is one for goods that go abroad
    customer = (await orders.orders(home)).orders.firstWhere((o) => o.subjectId != 'demo-customer-nordlicht').subjectId;
  });
  tearDown(() => container.dispose());

  /// One service line at [price] before its VAT of 20 %.
  StandaloneLine line(String price) => StandaloneLine(
    description: 'Work',
    quantity: '1',
    unitCode: 'unit',
    unitLabel: 'unit',
    unEceCode: 'C62',
    unitPrice: price,
  );

  /// A confirmed order of [type] over [price] before VAT, or over [lines]; 83.33 is 100.00 with it.
  Future<String> order([String price = '83.33', List<StandaloneLine>? lines, OrderType type = OrderType.sales]) async {
    final saved = await orders.saveDraft(
      home,
      input: OrderDraftInput(
        subjectId: customer,
        lines: lines ?? [line(price)],
        header: const CustomerOrderHeader().withKind(type),
      ),
    );
    await orders.confirm(home, saved.orderId, revision: saved.revision, version: saved.version);
    return saved.orderId;
  }

  Future<CustomerOrder> read(String id) async => orders.orderById(home, id);
  Future<OrderDeposits> deposits(String id) async => (await read(id)).payment.deposits!;

  /// Records [cents] on the order [id], paid today unless on [paidOn]; the event it answers.
  Future<String> record(String id, int cents, {int? vat, String? requestId, DateTime? paidOn}) => orders.recordPayment(
    home,
    id,
    input: OrderPaymentInput(
      amountMinor: cents,
      method: PaymentMethod.bankTransfer,
      paidOn: paidOn ?? money.standaloneInvoiceCommands.today,
      note: 'advance',
      depositVatMinor: vat,
    ),
    requestId: requestId ?? 'request-${++request}',
  );

  /// What the page is told of [cents] on the order [id], paid today unless on [paidOn].
  Future<PaymentDeposit> told(String id, int cents, {DateTime? paidOn}) =>
      orders.paymentDeposit(home, id, amountMinor: cents, paidOn: paidOn ?? money.standaloneInvoiceCommands.today);

  Future<void> decide(String event, {bool accept = true}) => money.eventRepository!.respond(event, accept: accept);

  /// Records [cents] on the order [id] and confirms it.
  Future<void> pay(String id, int cents) async => decide(await record(id, cents));

  Invoice invoiceOf(String id) => money.invoices.firstWhere((i) => i.id == id);
  int vatOf(Invoice i) => i.vatTotals.fold(0, (sum, v) => sum + v.vatCents);

  /// The final invoice of the order [id].
  Future<Invoice> finalInvoice(String id) async {
    final today = money.standaloneInvoiceCommands.today;
    final prep = await orders.prepareInvoice(home, id, serviceDate: today, dueOn: today);
    expect(prep.missing, isEmpty);
    final made = await orders.invoice(home, id, draftRevision: prep.draftRevision, requestId: 'final-$id');
    return invoiceOf(made.invoiceId);
  }

  test('a payment waits in the requests; confirmed it is in the ledger and makes a paid deposit invoice', () async {
    final id = await order();
    final shown = await told(id, 4000);
    expect((shown.state, shown.vatMinor), (PaymentDepositState.made, 667));
    final event = await record(id, 4000, vat: 667);
    expect(money.eventRepository!.events.firstWhere((e) => e.id == event).status, EventStatus.pending);
    expect((await deposits(id)).standing, isEmpty);
    expect((await read(id)).payment.advancePendingMinor, 4000);
    final before = money.ledger.length;

    await decide(event);

    expect(money.ledger.length, before + 1);
    final made = (await deposits(id)).standing.single;
    expect((made.amountMinor, made.vatMinor, made.dueMinor, made.fromPayment), (4000, 667, 0, true));
    final payment = (await read(id)).payment;
    expect((payment.advanceMinor, payment.advancePendingMinor), (0, 0));
  });

  test('the deposit invoice states the day the money came in, and never a day after today', () async {
    final id = await order();
    final today = money.standaloneInvoiceCommands.today;
    final before = DateTime(today.year, today.month, today.day - 40);
    expect((await told(id, 4000, paidOn: before)).vatMinor, 667);
    await decide(await record(id, 4000, vat: 667, paidOn: before));
    await decide(await record(id, 1000, paidOn: DateTime(today.year, today.month, today.day + 1)));
    final made = (await deposits(id)).standing.map((d) => invoiceOf(d.invoiceId)).toList();
    expect(made.map((i) => i.title), unorderedEquals([isoDay(before), isoDay(today)]));
    expect(made.map((i) => (i.dueOn, isoDay(i.issuedAt))).toSet(), {(today, isoDay(today))}, reason: 'issued and due today');
  });

  test('a refused payment makes nothing and gives its amount free', () async {
    final id = await order();
    final event = await record(id, 10000);
    await expectLater(record(id, 1), _refused(OrderRefusalKind.advanceTooHigh, ['0']));
    await decide(event, accept: false);
    expect((await deposits(id)).standing, isEmpty);
    await pay(id, 10000);
    expect((await deposits(id)).totalMinor, 10000);
  });

  test('a payment moved to another customer takes its deposit back, credited in full', () async {
    final id = await order();
    await pay(id, 4000);
    final made = (await deposits(id)).standing.single;
    const other = 'demo-customer-weiss';
    await DemoCreditMoves(money).moveCredit(
      creditId: money.ledger.last.id,
      toMemberId: other,
      reason: 'wrong customer',
      requestId: 'move',
    );
    expect(money.invoices.where((i) => i.creditOfInvoiceId == made.invoiceId).single.totalCents, -4000);
    expect((await deposits(id)).standing, isEmpty);
    await pay(id, 10000);
  });

  test('three payments use the order up: the final invoice is 0.00 and the VAT together is the one of the order', () async {
    final id = await order();
    for (final cents in [3333, 3333, 3334]) {
      await pay(id, cents);
    }
    final made = (await deposits(id)).standing;
    expect(made.map((d) => d.amountMinor), [3333, 3333, 3334]);
    final last = await finalInvoice(id);
    expect(last.totalCents, 0);
    expect(last.lines.where((l) => l.deductsDeposit), hasLength(3));
    expect(made.fold(vatOf(last), (sum, d) => sum + d.vatMinor), 1667);
    expect((await deposits(id)).applies, isFalse);
  });

  test('in Spain money received gets its deposit invoice, one for each payment, and none is asked before it', () async {
    // the rule of Spain, here for the country of the Demo's business
    final installed = ActiveTaxReference.current;
    addTearDown(() => ActiveTaxReference.install(installed));
    final rows = (jsonDecode(File('assets/instance/tax_reference.json').readAsStringSync()) as List).cast<Map<String, Object?>>();
    final spain = rows.where((r) => r['country'] == 'ES' && r['domain'] == 'issuing_gate' && '${r['key']}'.contains('deposit'));
    ActiveTaxReference.install(TaxReferenceSet.parse([
      for (final r in rows)
        if (r['country'] != 'FR' || !'${r['key']}'.contains('deposit')) r,
      for (final r in spain) {...r, 'country': 'FR'},
    ]));
    final id = await order();
    await expectLater(
      container.read(orderDepositPortProvider).prepare(home, id, ask: const DepositShare(30), dueOn: money.standaloneInvoiceCommands.today),
      throwsA(isA<QuoteDepositRefusal>().having((r) => r.kind, 'kind', QuoteDepositRefusalKind.receivedOnly)),
    );
    expect((await deposits(id)).noneReason, isNull);
    await pay(id, 4000);
    await pay(id, 2000);
    expect([for (final d in (await deposits(id)).standing) (d.amountMinor, d.fromPayment)], [(4000, true), (2000, true)]);
  });

  test('a deposit asked before the money holds payments and the final invoice until it is paid', () async {
    final id = await order();
    final port = container.read(orderDepositPortProvider);
    final today = money.standaloneInvoiceCommands.today;
    final prep = await port.prepare(home, id, ask: const DepositShare(30), dueOn: today);
    expect(prep.missing, isEmpty);
    final made = await port.issue(home, id, draftRevision: prep.draftRevision, requestId: 'ask');
    final again = await port.issue(home, id, draftRevision: prep.draftRevision, requestId: 'ask');
    expect((again.invoiceId, again.replayed), (made.invoiceId, true));

    await expectLater(record(id, 100), _refused(OrderRefusalKind.depositUnpaid, [made.number, '3000']));
    await expectLater(
      port.prepare(home, id, ask: const DepositShare(10), dueOn: today),
      _refused(OrderRefusalKind.depositUnpaid, [made.number, '3000']),
    );
    final held = await orders.prepareInvoice(home, id, serviceDate: today, dueOn: today);
    expect(held.missing, ['deposit_unpaid']);

    await money.invoiceCommands.matchInvoice(
      invoiceId: made.invoiceId,
      paymentLedgerId: money.seedPayment(customer, 3000),
      resolution: MatchResolution.exact,
    );
    await expectLater(
      port.prepare(home, id, ask: const DepositAmount(7001), dueOn: today),
      throwsA(isA<QuoteDepositRefusal>().having((r) => r.belowCents, 'below', 7001)),
    );
    await pay(id, 2000);
    final last = await finalInvoice(id);
    expect((last.totalCents, vatOf(last)), (5000, 1667 - 500 - 333));
  });

  test('what is missing for the invoice is named, and the payment gets it later, once', () async {
    final id = await order();
    money.invoiceMissing = ['seller_address'];
    expect((await told(id, 4000)).missing, ['seller_address']);
    await pay(id, 4000);
    final gap = (await deposits(id)).missing.single;
    expect(gap.amountMinor, 4000);
    expect(gap.missing, ['seller_address']);
    expect((await read(id)).payment.advanceMinor, 4000);

    money.invoiceMissing = [];
    for (var i = 0; i < 2; i++) {
      expect((await orders.makeDeposit(home, id, paymentId: gap.paymentId)).state, PaymentDepositState.made);
    }
    final all = await deposits(id);
    expect((all.standing.length, all.missing.length), (1, 0));
  });

  test('the same request is one payment, and a VAT that changed since it was shown refuses it', () async {
    final id = await order();
    final first = await record(id, 4000, requestId: 'same');
    expect(await record(id, 4000, requestId: 'same'), first);
    await expectLater(record(id, 1000, vat: 1), _refused(OrderRefusalKind.depositVatChanged));
    expect((await read(id)).payment.advancePendingMinor, 4000);
  });

  test('an amendment is not confirmed below the deposits, and a cancelled order still says them', () async {
    final id = await order();
    await pay(id, 4000);
    final next = await orders.amend(home, id);
    final saved = await orders.saveDraft(
      home,
      orderId: id,
      expectedVersion: next.version,
      input: OrderDraftInput(subjectId: customer, lines: [line('25.00')]),
    );
    await expectLater(
      orders.confirm(home, id, revision: saved.revision, version: saved.version),
      _refused(OrderRefusalKind.belowDeposits, ['1000']),
    );
    await orders.discardDraft(home, id);
    await orders.cancel(home, id, reason: 'no longer needed');
    final said = await deposits(id);
    expect((said.standing.single.amountMinor, said.applies), (4000, false));
  });

  test('closing the rest is refused while more was paid in advance than what was delivered costs', () async {
    const goods = StandaloneLine(
      lineId: 'goods-1',
      description: 'Lamp',
      quantity: '2',
      unitCode: 'unit',
      unitLabel: 'unit',
      unEceCode: 'C62',
      unitPrice: '41.665',
      supply: 'goods',
      itemId: 'lamp',
    );
    final saved = await orders.saveDraft(home, input: OrderDraftInput(subjectId: customer, lines: const [goods]));
    final id = saved.orderId;
    await orders.confirm(home, id, revision: saved.revision, version: saved.version);
    await pay(id, 6000);
    // the goods of this business leave on deliveries of their own
    orders.goodsLeaveWithInvoice = () => false;
    final before = orders.deliveredOf;
    final lamp = orders.linesInForce(home, id).single.lineId!;
    orders.deliveredOf = (order, invoice) =>
        order == id ? {lamp: ExactQuantity.parse('1')} : before(order, invoice);
    final rest = await orders.previewRest(home, id, revision: 1);
    await expectLater(
      orders.closeRest(home, id, revision: 1, reason: 'out of stock', requestId: 'rest'),
      _refused(OrderRefusalKind.restKept, [RestRefusalWords.advance, '${6000 - rest.totalAfter}']),
    );
  });

  test('a payment taken back after the final invoice leaves its deposit standing, unpaid', () async {
    final id = await order();
    await pay(id, 4000);
    final credit = money.ledger.last.id;
    expect((await finalInvoice(id)).totalCents, 6000);
    await money.onPaymentBack!(credit);
    final left = (await deposits(id)).standing.single;
    expect((left.amountMinor, left.dueMinor), (4000, 4000));
    expect(money.invoices.where((i) => i.creditOfInvoiceId == left.invoiceId), isEmpty);
  });

  test('a payment taken back at the bank credits the deposit made from it, and what waits for more is refused whole', () async {
    final id = await order();
    await pay(id, 4000);
    final credit = money.ledger.last.id;
    final deposit = (await deposits(id)).standing.single.invoiceId;
    final bank = container.read(bankStatementRepositoryProvider) as FakeBankStatementRepository;
    final line = bank.allLines.firstWhere((l) => l.isMoneyIn && l.status == BankLineStatus.open);
    // the owner is here before the rights are read
    bank.mayUnmatch = () => true;
    // the movement that brought the payment
    bank.paymentsByLine[line.id] = credit;
    // no undo reaches a closed period, and the deposit stays paid
    bank.booksClosedThrough = DateTime(2999);
    await expectLater(
      bank.unmatchIn(line.id, reason: 'returned', requestId: 'back-0'),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkb06)),
    );
    expect((await deposits(id)).standing.single.dueMinor, 0);
    expect(money.invoices.where((i) => i.creditOfInvoiceId == deposit), isEmpty);

    bank.booksClosedThrough = null;
    expect(await bank.unmatchIn(line.id, reason: 'returned', requestId: 'back-1'), BankLineStatus.open);
    expect(money.invoices.where((i) => i.creditOfInvoiceId == deposit).single.totalCents, -4000);
    expect((await deposits(id)).standing, isEmpty);
    expect(money.ledger.any((e) => e.id == credit), isFalse);
    final payment = (await read(id)).payment;
    expect((payment.advanceMinor, payment.advancePendingMinor), (0, 0));
    expect((await told(id, 10000)).state, PaymentDepositState.made);
  });

  test('a line whose price holds its VAT keeps that price on a confirmed order and in its deposit', () async {
    final id = await order('', [line('100').copyWith(grossPrice: true)]);
    final totals = (await read(id)).current!.totals!;
    expect((totals.totalCents, totals.netCents, totals.vatTotals.single.vatCents), (10000, 8333, 1667));
    expect((await told(id, 10000)).vatMinor, 1667);
    await pay(id, 10000);
    expect((await finalInvoice(id)).totalCents, 0);
  });

  test('a retail order gets its deposit invoice as a sales order does, and its final invoice takes it off', () async {
    final id = await order('83.33', null, OrderType.retail);
    expect((await read(id)).type, OrderType.retail);
    await pay(id, 2500);
    final made = (await deposits(id)).standing.single;
    expect((made.amountMinor, made.vatMinor, made.dueMinor), (2500, 417, 0));
    expect((await finalInvoice(id)).totalCents, 7500);
  });

  group('a day of closed books', () {
    late FakeBookPeriodRepository books;
    late DateTime day;

    setUp(() async {
      books = container.read(bookPeriodRepositoryProvider) as FakeBookPeriodRepository;
      final today = money.standaloneInvoiceCommands.today;
      day = DateTime(today.year, today.month, today.day - 3);
    });

    /// Closes the books of [day].
    Future<void> close() => books.close(home, day, day);

    /// The day the VAT of the one deposit of the order [id] falls due, which the return reads.
    Future<DateTime> vatDay(String id) async {
      final at = money.invoiceMatchesStore[(await deposits(id)).standing.single.invoiceId]!.matchedAt;
      return DateTime(at.year, at.month, at.day);
    }

    final closed = throwsA(
      anyOf(
        isA<Refusal>().having((r) => r.code, 'code', DkCode.dkb08),
        isA<PostgrestException>().having((r) => r.code, 'code', DkCode.dkb08),
      ),
    );

    test('takes no payment; the day before still does, and its VAT falls on it', () async {
      final id = await order();
      final before = DateTime(day.year, day.month, day.day - 1);
      await close();
      await expectLater(record(id, 4000, paidOn: day), closed);
      expect((await read(id)).payment.advancePendingMinor, 0, reason: 'nothing was recorded');
      await decide(await record(id, 4000, paidOn: before));
      expect(await vatDay(id), before);
    });

    test('that closed before the invoice is made keeps the VAT in the open period', () async {
      final id = await order();
      money.invoiceMissing = ['seller_address'];
      await decide(await record(id, 4000, paidOn: day));
      money.invoiceMissing = [];
      await close();
      final gap = (await deposits(id)).missing.single;
      await orders.makeDeposit(home, id, paymentId: gap.paymentId);
      expect(await vatDay(id), money.standaloneInvoiceCommands.today);
    });

    test('that closed while the payment waited stops its confirmation, and the payment waits on', () async {
      final id = await order();
      final event = await record(id, 4000, paidOn: day);
      await close();
      await expectLater(decide(event), closed);
      expect((await read(id)).payment.advancePendingMinor, 4000);
      expect((await deposits(id)).standing, isEmpty);
    });
  });

  test('each deposit takes what the rates still have, so none is ever passed', () {
    Map<String, Object?> frozen(num percent, int gross) => {
      'vat_percent': percent,
      'vat_category': 'S',
      'commercial': {
        'line_id': 'l-$percent',
        'supply': 'general',
        'amounts': {'gross_minor': '$gross'},
      },
    };
    final lines = [frozen(20, 12000), frozen(5.5, 10550)];
    final taken = {(20, 'S', 'service'): 12000, (5.5, 'S', 'service'): 550};
    final parts = demoDepositSplit(lines, const [], 10000, taken: taken);
    expect([for (final p in parts) (p.percent, p.cents)], [(5.5, 10000)]);
    expect(demoDepositSplit(lines, const [], 1, taken: {...taken, (5.5, 'S', 'service'): 10550}), isEmpty);
  });

  test('a return order takes no payment, and one request id is not two payments', () async {
    final a = await order();
    final b = await order();
    await record(a, 4000, requestId: 'one');
    await expectLater(record(b, 4000, requestId: 'one'), throwsA(isA<Refusal>()));
      final saved = await orders.saveDraft(
      home,
      input: OrderDraftInput(
        subjectId: customer,
        lines: const [
          StandaloneLine(
            description: 'Work',
            quantity: '1',
            unitCode: 'unit',
            unitLabel: 'unit',
            unEceCode: 'C62',
            unitPrice: '83.33',
          ),
        ],
        header: CustomerOrderHeader({OrderTypeKeys.type: OrderType.returnOrder.wire, OrderTypeKeys.returnsOrder: a}),
      ),
    );
    await orders.confirm(home, saved.orderId, revision: saved.revision, version: saved.version);
    expect((await deposits(saved.orderId)).applies, isFalse);
    await expectLater(record(saved.orderId, 100), _refused(OrderRefusalKind.returnNotMoved));
  });
}
