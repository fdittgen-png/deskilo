// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery term in the Demo, as the server treats it: the answer about goods abroad names it only while the business
// delivers goods, and the invoice of an order keeps a copy of it.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _ws = 'ws-1';

/// The Demo with a customer at home whose order for goods, collected in Lyon, names EXW Lyon.
class _Bench {
  _Bench() {
    fixture.stores.home.billingCustomers.seed(
      _ws,
      const BillingParty(
        subjectId: 'c-quai',
        revision: 1,
        draft: BillingPartyDraft(company: 'Quai Nord', street: '1 quai', city: 'Pezenas', countryCode: 'FR'),
      ),
    );
  }

  final fixture = DemoFixture.build();
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// Switches the deliveries of goods on or off in the business.
  Future<void> deliveries({required bool on}) async {
    final space = fixture.workspaces.workspaces.firstWhere((w) => w.id == _ws);
    await fixture.workspaces.setFeatureFlags(_ws, {
      for (final MapEntry(:key, :value) in space.featureFlags.entries)
        if (value is bool) key: value,
      WorkspaceFeature.goodsDelivery.dbKey: on,
    });
  }

  /// Saves the order; its answer about goods abroad.
  Future<OrderSaved> order() => orders.saveDraft(
    _ws,
    input: const OrderDraftInput(
      subjectId: 'c-quai',
      lines: [
        StandaloneLine(
          description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
          supply: 'goods', itemId: 'demo-item-mugs',
        ),
      ],
      header: CustomerOrderHeader({'delivery_mode': 'pickup', 'delivery_term': {'code': 'EXW', 'place': 'Lyon'}}),
    ),
  );

  /// The delivery term the answer about the goods of the order [id] names.
  Future<String?> answered(String id) async => (await orders.orderById(_ws, id)).draft!.goodsAbroad!.term?.text;

  /// The invoice of a new order.
  Future<Invoice> invoiced() async {
    final saved = await order();
    await orders.confirm(_ws, saved.orderId, revision: saved.revision, version: saved.version);
    fixture.space(DemoSpaceKey.home).money.standaloneInvoiceCommands
      ..goodsOnDelivery = (() => true)
      ..goods ??= DemoStockLedger(_ws, DemoStockConfigCommands(_ws), null, null, DemoUnitConversions());
    final prep = await orders.prepareInvoice(_ws, saved.orderId, serviceDate: fixture.seededAt, dueOn: fixture.seededAt);
    expect(prep.missing, isEmpty);
    final made = await orders.invoice(_ws, saved.orderId, draftRevision: prep.draftRevision, requestId: saved.orderId);
    return fixture.space(DemoSpaceKey.home).money.invoices.firstWhere((i) => i.id == made.invoiceId);
  }
}

void main() {
  test('the answer about goods abroad names the term only while goods are delivered', () async {
    final bench = _Bench();
    final saved = await bench.order();
    await bench.deliveries(on: true);
    expect(await bench.answered(saved.orderId), 'EXW Lyon');
    await bench.deliveries(on: false);
    expect(await bench.answered(saved.orderId), isNull);
  });

  test('the invoice of an order keeps its term, and names none while goods are not delivered', () async {
    final bench = _Bench();
    await bench.deliveries(on: true);
    expect((await bench.invoiced()).deliveryTerm, 'EXW Lyon');
    await bench.deliveries(on: false);
    expect((await bench.invoiced()).deliveryTerm, '');
  });

  testWidgets('the page of the invoice says the term it kept, and nothing without one', (tester) async {
    final bench = _Bench();
    await bench.deliveries(on: true);
    final named = await bench.invoiced();
    await bench.deliveries(on: false);
    final without = await bench.invoiced();
    await tester.binding.setSurfaceSize(const Size(900, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final (invoice, shown) in [(named, findsOneWidget), (without, findsNothing)]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpApp(tester, InvoicePage(invoiceId: invoice.id), overrides: demoOverrides(bench.fixture));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('invoice-page-${invoice.id}')), findsOneWidget);
      expect(find.byKey(const ValueKey('invoice-delivery-term')), shown);
    }
  });
}
