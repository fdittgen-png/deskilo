// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers for goods sold to another country as the server does: the same facts are asked on the order and on its
// invoice, the number has to be checked on the day, and the invoice then takes no VAT.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/data/money/demo_vies_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_goods_abroad.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1', _customer = 'c-berlin';

const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

/// The Demo in France with a business in Germany as a customer.
class _Bench {
  _Bench() {
    final all = fixture.workspaces.workspaces;
    final at = all.indexWhere((w) => w.id == _ws);
    all[at] = all[at].copyWith(countryCode: 'FR', postalCode: '34120', vatRegime: 'vat_registered');
    fixture.stores.home.billingCustomers.seed(_ws, const BillingParty(
      subjectId: _customer, revision: 1, capacity: 'business',
      draft: BillingPartyDraft(
        company: 'Kunde GmbH', street: 'Hauptstr. 1', postalCode: '10115', city: 'Berlin', countryCode: 'DE',
        vatId: 'DE100000017',
      ),
    ));
  }

  final fixture = DemoFixture.build();
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// Has the Demo's checking service asked about the customer's number.
  Future<void> check() => DemoViesRepository(
    vatIdOf: (id) => demoCheckedVatIdOf(fixture, id), now: () => fixture.seededAt, checks: fixture.viesChecks,
  ).checkVies(_ws, _customer);

  /// Saves the order of mugs that the business sends to the customer.
  Future<OrderSaved> order() => orders.saveDraft(_ws, input: const OrderDraftInput(
    subjectId: _customer,
    lines: [_mugs],
    header: CustomerOrderHeader({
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
    final checks = {...bench.fixture.viesChecks};
    bench.fixture.viesChecks.clear();
    final waits = await bench.orders.prepareInvoice(_ws, saved.orderId, serviceDate: day, dueOn: day);
    expect(waits.missing, ['line_1_goods_vat_check']);
    bench.fixture.viesChecks.addAll(checks);
    final prep = await bench.orders.prepareInvoice(_ws, saved.orderId, serviceDate: day, dueOn: day);
    expect(prep.missing, isEmpty);
    final made = await bench.orders.invoice(_ws, saved.orderId, draftRevision: prep.draftRevision, requestId: 'berlin');
    final invoice = bench.fixture.space(DemoSpaceKey.home).money.invoices.firstWhere((i) => i.id == made.invoiceId);
    expect(invoice.lines.single.vatCategory, 'K');
    expect(invoice.lines.single.vatPercent, 0);
    expect(invoice.totalCents, 1900);
  });
}
