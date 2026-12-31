// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "The price includes tax" on a line of the order form: where it is asked, what the next line takes over, what the line and the order
// come to, and what is saved.
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/supplier_billed.dart';
import 'package:deskilo/features/money/domain/supplier_item_terms.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_price_vat.dart';
import 'package:deskilo/features/money/providers/agreed_articles_provider.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_billed_provider.dart';
import 'package:deskilo/features/money/providers/supplier_item_terms_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_schema_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/purchase_orders_app.dart';

const _items = [ServiceItem(id: 'beer', workspaceId: 'ws', name: 'Beer', priceCents: 900, active: true, vatRateId: 'r-20')];
final _today = DateTime(2026, 12, 30);

/// A line that was saved with the VAT in its price.
const _chairs = PurchaseOrderLineDraft(
  description: 'Chairs',
  quantity: 2,
  unitPriceCents: 17000,
  priceGross: true,
  vatRatePercent: 20,
  vatRateId: 'r-20',
);

/// Pumps the orders of a business under [regime] on a server at [schema], at [size] with text at [scale]; [old] is a draft saved before.
Future<FakePurchaseOrderRepository> _open(
  WidgetTester tester, {
  Size size = const Size(1440, 1000),
  double scale = 1,
  String regime = 'vat_registered',
  int? schema = orderPriceWithVatSince,
  PurchaseOrderLineDraft? old,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final suppliers = FakeSupplierRepository();
  await suppliers.save('ws', const SupplierDraft(name: 'Metro', countryCode: 'FR'));
  final orders = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => _items, now: () => _today);
  if (old != null) await orders.save('ws', 'old', PurchaseOrderDraft(supplierId: suppliers.suppliers.single.id, lines: [old]));
  await tester.pumpWidget(
    purchaseOrdersApp([
      currentWorkspaceProvider.overrideWith(
        (ref) async => Workspace(
          id: 'ws',
          name: 'Bar',
          countryCode: 'FR',
          currencyCode: 'EUR',
          timezone: 'Europe/Paris',
          inviteCode: 'x',
          vatRegime: regime,
        ),
      ),
      currentWorkspaceSchemaProvider.overrideWithValue(schema),
      myMemberProvider.overrideWith((ref) async => null),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageServices}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
      purchaseRepositoryProvider.overrideWithValue(FakePurchaseRepository()),
      businessDayProvider.overrideWithValue(_today),
      supplierBilledProvider.overrideWith((ref, key) async => SupplierBilled.none),
      servicesProvider.overrideWith((ref) async => _items),
      pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece')]),
      itemOrderUnitsProvider.overrideWith(
        (ref, key) async => const ItemOrderUnits(units: [LineUnit(code: 'piece')], defaultUnit: 'piece', inventoryUnit: 'piece'),
      ),
      supplierItemTermsProvider.overrideWith(
        (ref, key) async => const SupplierItemTerms(purchaseUnit: 'piece', netPriceCents: 1000, priceCurrency: 'EUR'),
      ),
      agreedArticleSaverProvider.overrideWithValue((workspaceId, article, requestId) async {}),
      vatRatesProvider.overrideWith((ref) async => const [VatRate(id: 'r-20', label: 'Standard', percent: 20)]),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
    ]),
  );
  await _settle(tester);
  return orders;
}

/// Lets the page read and move, without waiting for what never ends.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Taps what stands under [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await _settle(tester);
}

/// Picks [option] in the field [key].
Future<void> _pick(WidgetTester tester, String key, String option) async {
  await _tap(tester, key);
  await tester.tap(find.textContaining(option).last);
  await _settle(tester);
}

/// Types [text] into the field [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_key(key));
  await tester.enterText(_key(key), text);
  await tester.pump();
}

/// Types line [i]: two chairs at 170.00 under 20 % VAT.
Future<void> _typeChairs(WidgetTester tester, [int i = 0]) async {
  await _type(tester, 'purchase-order-desc-$i', 'Chairs $i');
  await _type(tester, 'purchase-order-qty-$i', '2');
  await _type(tester, 'purchase-order-price-$i', '170.00');
  await _pick(tester, 'purchase-order-vat-$i', '20');
}

/// Whether the switch of line [i] is on.
bool _on(WidgetTester tester, int i) =>
    tester.widget<Switch>(find.descendant(of: _key('purchase-order-gross-$i'), matching: find.byType(Switch))).value;

void main() {
  for (final (width, scale) in [(360.0, 2.0), (1440.0, 2.0), (1440.0, 1.0)]) {
    testWidgets('two at 170.00 with the VAT in the price are 340.00, at $width and text times $scale', (tester) async {
      final orders = await _open(tester, size: Size(width, 1000), scale: scale);
      await _tap(tester, 'purchase-order-new');
      await _pick(tester, 'purchase-order-supplier', 'Metro');
      expect(_key('purchase-order-gross-0'), findsNothing, reason: 'the line has no rate yet');
      await _typeChairs(tester);
      expect(_on(tester, 0), isFalse);
      await _tap(tester, 'purchase-order-gross-0');
      expect(find.descendant(of: _key('purchase-order-price-0'), matching: find.text('Price including tax')), findsOneWidget);
      expect(find.descendant(of: _key('purchase-order-line-0'), matching: find.textContaining('340.00')), findsOneWidget);
      final summary = _key('purchase-order-summary');
      for (final amount in ['283.33', '56.67', '340.00']) {
        expect(find.descendant(of: summary, matching: find.textContaining(amount)), findsOneWidget, reason: amount);
      }
      expect(tester.takeException(), isNull);
      await _tap(tester, 'purchase-order-save');
      final saved = orders.orders.single;
      expect((saved.lines.single.priceGross, saved.lines.single.unitPriceCents, saved.totalCents), (true, 17000, 34000));
    });
  }

  testWidgets('the next line has the choice of the line before it, and taking its rate away takes the choice away', (tester) async {
    await _open(tester);
    await _tap(tester, 'purchase-order-new');
    await _typeChairs(tester);
    await _tap(tester, 'purchase-order-gross-0');
    await _tap(tester, 'purchase-order-add-line');
    expect(_key('purchase-order-gross-1'), findsNothing);
    await _typeChairs(tester, 1);
    expect(_on(tester, 1), isTrue);
    await _pick(tester, 'purchase-order-vat-1', 'No VAT');
    expect(_key('purchase-order-gross-1'), findsNothing);
    await _pick(tester, 'purchase-order-vat-1', '20');
    expect((_on(tester, 0), _on(tester, 1)), (true, false));
  });

  testWidgets('the price of a supplier article is one before VAT', (tester) async {
    await _open(tester);
    await _tap(tester, 'purchase-order-new');
    await _pick(tester, 'purchase-order-supplier', 'Metro');
    await _typeChairs(tester);
    await _tap(tester, 'purchase-order-gross-0');
    await _tap(tester, 'purchase-order-add-line');
    await _pick(tester, 'purchase-order-item-1', 'Beer');
    expect((_on(tester, 0), _on(tester, 1)), (true, false));
  });

  for (final (name, regime, schema) in [
    ('without VAT', 'not_subject', orderPriceWithVatSince),
    ('with an older server', 'vat_registered', orderPriceWithVatSince - 1),
    ('with a server that did not say its age', 'vat_registered', null),
  ]) {
    testWidgets('nothing is asked $name', (tester) async {
      await _open(tester, regime: regime, schema: schema);
      await _tap(tester, 'purchase-order-new');
      if (regime == 'vat_registered') await _typeChairs(tester);
      expect(_key('purchase-order-gross-0'), findsNothing);
      expect(find.text('The price includes tax'), findsNothing);
    });
  }

  testWidgets('an order that has such a price shows it, whatever the server said of its age', (tester) async {
    final orders = await _open(tester, schema: null, old: _chairs);
    final reference = orders.orders.single.reference;
    await openOrder(tester, reference);
    expect(find.textContaining('Price including tax'), findsWidgets);
    expect(find.textContaining('340.00'), findsWidgets);
    await _tap(tester, 'purchase-order-edit-$reference');
    expect(_on(tester, 0), isTrue);
  });
}
