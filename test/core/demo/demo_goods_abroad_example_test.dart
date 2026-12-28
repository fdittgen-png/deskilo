// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo opens with a sale of goods without VAT that can be followed to its proof, and with a quote for goods abroad that
// asks for the one fact it lacks.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_goods_abroad.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_goods_abroad_seed.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1', _customer = 'demo-customer-nordlicht';

void main() {
  late DemoFixture fixture;
  setUp(() => fixture = DemoFixture.build());

  /// The invoice of the example, as the business holds it before any page was opened.
  Invoice example() => fixture.money.invoices.singleWhere((i) => i.id == demoAbroadInvoiceId(fixture.seededAt));

  test('the invoice to the company in Germany has no VAT and waits for its second paper', () async {
    final invoice = example(), proofs = demoGoodsProofsOf(fixture, DemoSpaceKey.home);
    expect((invoice.totalCents, invoice.lines.single.vatCategory, invoice.lines.single.vatPercent), (95000, 'K', 0));
    expect(invoice.buyerParty?.vatId, 'DE100000017');
    expect(invoice.unionDelivery?.on, invoice.issuedAt);
    expect([for (final w in await proofs.missing(_ws)) w.number], [invoice.number]);
    final held = await proofs.ofInvoice(_ws, invoice.id);
    expect(held.records.single.kind, GoodsProofKind.transport);
    expect(held.ways.single.missing, [GoodsProofGap.secondPaper]);
    await proofs.record(_ws, invoice.id, (
      to: null, kind: GoodsProofKind.payment, issuer: 'Beispielbank', reference: 'K-1', paperOn: DateUtils.dateOnly(fixture.seededAt), note: '',
    ));
    expect(await proofs.missing(_ws), isEmpty);
  });

  test('its order is delivered and invoiced, and a new invoice of the same order would freeze the same line', () async {
    final orders = demoCustomerOrders(fixture, DemoSpaceKey.home), invoice = example();
    final order = await orders.orderById(_ws, orders.orderInvoicedAs(_ws, invoice.id)!);
    expect((order.subjectId, order.status, order.somethingLeft), (_customer, OrderStatus.invoiced, false));
    final sold = order.revisions.last;
    expect(sold.goodsAbroad!.lines.single.answer.word, 'free_union');
    // the twin: the Demo's own way from an order to its invoice, on the day of the visit
    await demoViesRepository(fixture).checkVies(_ws, _customer);
    final again = await orders.saveDraft(_ws, input: OrderDraftInput(
      subjectId: _customer, lines: sold.lines, header: const CustomerOrderHeader({
        'delivery_mode': 'delivered', 'addresses': {'delivery': {'source': 'customer'}}, 'goods_way': {'sender': 'carrier_business'},
      }),
    ));
    await orders.confirm(_ws, again.orderId, revision: again.revision, version: again.version);
    fixture.money.standaloneInvoiceCommands
      ..goodsOnDelivery = (() => true)
      ..goods ??= DemoStockLedger(_ws, DemoStockConfigCommands(_ws), null, null, DemoUnitConversions());
    final day = fixture.seededAt;
    final prepared = await orders.prepareInvoice(_ws, again.orderId, serviceDate: day, dueOn: day);
    expect(prepared.missing, isEmpty);
    final made = await orders.invoice(_ws, again.orderId, draftRevision: prepared.draftRevision, requestId: 'twin');
    final twin = fixture.money.invoices.firstWhere((i) => i.id == made.invoiceId);
    /// What an invoice froze of its one line, the days and the identity of the line aside.
    Object? frozen(Invoice i) {
      final line = i.lines.single, facts = (line.commercial! as CommercialLineV1).taxFacts['free_of_vat']! as Map;
      return (line.label, line.amountCents, line.vatCategory, line.vatPercent, facts['kind'], facts['from'], facts['to'],
          facts['sender'], facts.keys.toSet().length, i.vatTotals.single.category, i.totalCents);
    }

    expect(frozen(invoice), frozen(twin));
  });

  test('the customer has a second VAT number, and the quote asks who sends the goods until it is said', () async {
    final customers = fixture.stores.home.billingCustomers, quotes = fixture.stores.home.customerQuotes;
    expect([for (final n in customers.vatNumbers.all(_ws, _customer)) n.country], ['DE', 'PL']);
    demoCustomerOrders(fixture, DemoSpaceKey.home);
    final open = (await quotes.quotes(_ws)).firstWhere((q) => q.subjectId == _customer && q.draft != null);
    expect([for (final m in open.draft!.goodsAbroad!.lines.single.missing) m.word], ['sender']);
    final draft = open.draft!;
    await quotes.saveDraft(_ws, quoteId: open.id, expectedVersion: draft.draftVersion, input: QuoteDraftInput(
      subjectId: _customer, lines: draft.lines, issuedOn: draft.issuedOn, validUntil: draft.validUntil,
      header: QuoteHeader.fromJson(const {
        'delivery_mode': 'delivered', 'addresses': {'delivery': {'source': 'customer'}}, 'goods_way': {'sender': 'carrier_business'},
      }),
    ));
    final said = (await quotes.quote(_ws, open.id)).draft!;
    expect(said.goodsAbroad!.lines.single.answer.word, 'free_union');
  });
}
