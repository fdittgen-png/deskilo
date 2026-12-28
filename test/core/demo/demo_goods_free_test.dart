// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers for goods sold to another country as the server does: the same facts are asked on the order and on its
// invoice, the number has to be checked on the day, and the invoice then takes no VAT.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/data/money/standalone/demo_goods_abroad.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_goods_abroad.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/vies_check.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _ws = 'ws-1', _customer = 'c-berlin';

const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

const _cable = StandaloneLine(
  description: 'Cable', quantity: '2', unitCode: 'm', unitLabel: 'm', unEceCode: 'MTR', unitPrice: '1.35',
  supply: 'goods', itemId: 'demo-item-cable',
);

/// The Demo in France with a business in Germany as a customer.
class _Bench {
  _Bench() {
    final all = fixture.workspaces.workspaces;
    final at = all.indexWhere((w) => w.id == _ws);
    all[at] = all[at].copyWith(countryCode: 'FR', postalCode: '34120', vatRegime: 'vat_registered');
    record();
  }

  /// Keeps the customer's record with its place in [city] and [postalCode].
  void record({String city = 'Berlin', String postalCode = '10115'}) {
    fixture.stores.home.billingCustomers.of(_ws).removeWhere((c) => c.subjectId == _customer);
    fixture.stores.home.billingCustomers.seed(_ws, BillingParty(
      subjectId: _customer, revision: 1, capacity: 'business',
      draft: BillingPartyDraft(
        company: 'Kunde GmbH', street: 'Hauptstr. 1', postalCode: postalCode, city: city, countryCode: 'DE',
        vatId: 'DE100000017',
      ),
    ));
  }

  final fixture = DemoFixture.build();
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// Has the Demo's checking service asked about the customer's number.
  Future<void> check() => demoViesRepository(fixture).checkVies(_ws, _customer);

  /// Saves the order of mugs that the business sends to the customer.
  Future<OrderSaved> order({StandaloneLine line = _mugs}) => orders.saveDraft(_ws, input: OrderDraftInput(
    subjectId: _customer,
    lines: [line],
    header: const CustomerOrderHeader({
      'delivery_mode': 'delivered',
      'addresses': {'delivery': {'source': 'customer'}},
      'goods_way': {'sender': 'business'},
    }),
  ));
}

void main() {
  test('who sends the goods is kept without what was left empty, and a word the server does not know is refused', () async {
    final bench = _Bench();
    Future<Object?> way(Map<String, Object?> said) async {
      final saved = await bench.orders.saveDraft(_ws, input: OrderDraftInput(
        subjectId: _customer, lines: const [_mugs], header: CustomerOrderHeader({'delivery_mode': 'pickup', 'goods_way': said}),
      ));
      return (await bench.orders.orderById(_ws, saved.orderId)).draft!.header.toWire()['goods_way'];
    }

    expect(await way({'sender': 'customer', 'to': ''}), {'sender': 'customer'});
    expect(await way({'sender': 'customer', 'to': 'de'}), {'sender': 'customer', 'to': 'DE'});
    for (final (said, fact) in [
      ({'sender': 'nobody'}, 'goods_way_sender'), ({'to': 'Germany'}, 'goods_way_to'), ({'from': 'FR'}, 'goods_way'),
    ]) {
      await expectLater(way(said), throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', [fact])));
    }
  });

  test('an order and its invoice ask for the check of the number, and the invoice then takes no VAT', () async {
    final bench = _Bench();
    final saved = await bench.order();
    final open = (await bench.orders.orderById(_ws, saved.orderId)).draft!;
    expect(open.goodsAbroad!.lines.single.missing.map((m) => m.word), ['vat_check']);
    await expectLater(bench.orders.confirm(_ws, saved.orderId, revision: saved.revision, version: saved.version), throwsA(anything));
    await bench.check();
    final free = (await bench.orders.orderById(_ws, saved.orderId)).draft!;
    expect(free.goodsAbroad!.lines.single.answer.word, 'free_union');
    await bench.orders.confirm(_ws, saved.orderId, revision: saved.revision, version: saved.version);
    bench.fixture.space(DemoSpaceKey.home).money.standaloneInvoiceCommands
      ..goodsOnDelivery = (() => true)
      ..goods ??= DemoStockLedger(_ws, DemoStockConfigCommands(_ws), null, null, DemoUnitConversions());
    final day = bench.fixture.seededAt;
    // the check is lost: the invoice waits for one of its own day
    final check = bench.fixture.viesChecks.of(_customer, 'DE100000017');
    bench.fixture.viesChecks.keep(_customer, const ViesCheck(vatId: 'DE100000017', status: ViesStatus.none));
    final waits = await bench.orders.prepareInvoice(_ws, saved.orderId, serviceDate: day, dueOn: day);
    expect(waits.missing, ['line_1_goods_vat_check']);
    bench.fixture.viesChecks.keep(_customer, check);
    final prep = await bench.orders.prepareInvoice(_ws, saved.orderId, serviceDate: day, dueOn: day);
    expect(prep.missing, isEmpty);
    final made = await bench.orders.invoice(_ws, saved.orderId, draftRevision: prep.draftRevision, requestId: 'berlin');
    final invoice = bench.fixture.space(DemoSpaceKey.home).money.invoices.firstWhere((i) => i.id == made.invoiceId);
    expect(invoice.lines.single.vatCategory, 'K');
    expect(invoice.lines.single.vatPercent, 0);
    expect(invoice.totalCents, 1900);
    // the invoice keeps why, for its print and for what is reported of it
    expect(invoice.lines.single.goodsFreeOfVat?.to, 'DE');
    expect(invoice.unionDelivery?.on, DateUtils.dateOnly(day));
    expect(invoice.lines.single.goodsFreeOfVat?.day, DateUtils.dateOnly(day));
  });

  testWidgets('the sheet that makes the invoice asks for the check of the day, though the order was confirmed with an older one', (tester) async {
    final bench = _Bench();
    await bench.check();
    // no mugs: the Demo delivers a part of every confirmed order of those
    final saved = await bench.order(line: _cable);
    await bench.orders.confirm(_ws, saved.orderId, revision: saved.revision, version: saved.version);
    final checked = bench.fixture.viesChecks.of(_customer, 'DE100000017');
    bench.fixture.viesChecks.keep(_customer, ViesCheck(
      vatId: checked.vatId, status: checked.status, checkedAt: checked.checkedAt!.subtract(const Duration(days: 2)),
    ));
    await tester.binding.setSurfaceSize(const Size(900, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester, CustomerOrderScreen(orderId: saved.orderId), overrides: demoOverrides(bench.fixture));
    await tester.pumpAndSettle();
    Finder key(String k) => find.byKey(ValueKey(k));
    Future<void> press(String k) async {
      await tester.ensureVisible(key(k).last);
      await tester.tap(key(k).last);
      await tester.pumpAndSettle();
    }

    if (key('order-invoice').evaluate().isEmpty) await press('order-more');
    await press('order-invoice');
    await press('order-invoice-check');
    expect(key('goods-abroad-ask-vat_check'), findsOneWidget);
    await press('goods-abroad-do-check');
    expect(key('goods-abroad-ask-vat_check'), findsNothing);
    expect(find.text('Without VAT: goods for a business in Germany.'), findsWidgets);
    expect(key('order-invoice-missing'), findsNothing);
  });

  test('a postal code filled in later counts for the copy in an order only while the record names the same town', () async {
    final bench = _Bench()..record(postalCode: '');
    final saved = await bench.order();
    Future<bool> asked() async => (await bench.orders.orderById(_ws, saved.orderId)).draft!.goodsAbroad!.lines.single.missing
        .contains(GoodsAbroadAnswer.postalCode);
    expect(await asked(), isTrue);
    bench.record(city: ' BER lin');
    expect(await asked(), isFalse);
    bench.record(city: 'Hamburg', postalCode: '20095');
    expect(await asked(), isTrue);
  });

  test('the newest answer about a number is the one that counts', () {
    final day = DateTime(2026, 10, 5), bench = _Bench();
    final checks = bench.fixture.viesChecks
      ..keep(_customer, ViesCheck(vatId: 'DE100000017', status: ViesStatus.valid, checkedAt: day.subtract(const Duration(days: 3))))
      ..keep(_customer, ViesCheck(vatId: 'DE 100000017', status: ViesStatus.invalid, checkedAt: day));
    expect(checks.stateOf(_customer, 'DE100000017', day, days: 30), 'invalid');
  });

  test('what was said on a quote about the sender holds for its order, and the quote counts no VAT', () async {
    final bench = _Bench();
    await bench.check();
    final quotes = bench.fixture.stores.home.customerQuotes;
    final saved = await quotes.saveDraft(_ws, input: QuoteDraftInput(
      subjectId: _customer, lines: const [_mugs],
      header: QuoteHeader(handover: DocumentHandover.of(const {
        'delivery_mode': 'delivered', 'addresses': {'delivery': {'source': 'customer'}}, 'goods_way': {'sender': 'business'},
      })),
    ));
    await quotes.send(_ws, saved.quoteId, revision: saved.revision, version: saved.version);
    await quotes.recordDecision(_ws, saved.quoteId, QuoteDecisionInput(
      accepted: true, revision: saved.revision, decidedOn: DateUtils.dateOnly(bench.fixture.seededAt), source: 'verbal',
    ));
    final order = await bench.orders.orderById(_ws, (await bench.orders.fromQuote(_ws, saved.quoteId)).orderId);
    expect(order.draftHeader.toWire()['goods_way'], {'sender': 'business'});
    expect(order.draft!.goodsAbroad!.lines.single.answer.word, 'free_union');
  });

  test('a delivery charge follows its goods, and has no VAT of its own to take beside goods that differ', () {
    const charge = StandaloneLine(
      description: 'Delivery', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '5.00',
      charge: DocumentCharge(code: 'delivery', auto: false, group: 'delivery'),
    );
    String? category(List<String> answers) => DemoGoodsAbroad.categoryOf({
      'customer_country': 'DE', 'seller_country': 'FR',
      'lines': [for (final a in answers) {'line_id': a, 'answer': a}],
    }, charge, const [_mugs, _cable, charge], 'S');
    expect(category(['free_union', 'free_union']), 'K');
    expect(category(['free_union', 'home_vat']), isNull);
  });
}
