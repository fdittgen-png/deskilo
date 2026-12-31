// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A line of a purchase order names the variant that is ordered: the form asks for it as soon as the item has some, lets it stay open,
// and keeps what a line has while the variants cannot be read. The order, its paper and the refusal of the server say it by name.
import 'dart:convert';

import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/line_variant.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_report.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/supplier_billed.dart';
import 'package:deskilo/features/money/domain/supplier_item_terms.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_refusals.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/item_variants_provider.dart';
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
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/purchase_orders_app.dart';

const _items = [
  ServiceItem(id: 'shirt', workspaceId: 'ws', name: 'Shirt', priceCents: 900, active: true),
  ServiceItem(id: 'mug', workspaceId: 'ws', name: 'Mug', priceCents: 900, active: true),
];

const _red = LineVariant(id: 'v-red', label: 'Colour: Red');
const _blue = LineVariant(id: 'v-blue', label: 'Colour: Blue');

/// Pumps the orders of a business that sells shirts in two colours; [old] is a draft saved before, [read] answers the variants in use.
Future<FakePurchaseOrderRepository> _open(WidgetTester tester, {PurchaseOrderLineDraft? old, List<LineVariant> Function(String item)? read}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final suppliers = FakeSupplierRepository();
  await suppliers.save('ws', const SupplierDraft(name: 'Metro', countryCode: 'FR'));
  final today = DateTime(2026, 11, 4);
  final orders = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => _items, now: () => today)
    ..variantsOf = (_, item) async => item == 'shirt'
        ? [(id: 'v-red', label: 'Colour: Red', active: true), (id: 'v-blue', label: 'Colour: Blue', active: true), (id: 'v-old', label: 'Colour: Grey', active: old != null)]
        : const [];
  if (old != null) await orders.save('ws', 'old', PurchaseOrderDraft(supplierId: suppliers.suppliers.single.id, lines: [old]));
  await tester.pumpWidget(
    purchaseOrdersApp([
      currentWorkspaceProvider.overrideWith(
        (ref) async => const Workspace(id: 'ws', name: 'Bar', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'x'),
      ),
      myMemberProvider.overrideWith((ref) async => null),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
      purchaseRepositoryProvider.overrideWithValue(FakePurchaseRepository()),
      businessDayProvider.overrideWithValue(today),
      supplierBilledProvider.overrideWith((ref, key) async => SupplierBilled.none),
      servicesProvider.overrideWith((ref) async => _items),
      pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece')]),
      itemOrderUnitsProvider.overrideWith((ref, key) async => const ItemOrderUnits(units: [LineUnit(code: 'piece')], inventoryUnit: 'piece')),
      supplierItemTermsProvider.overrideWith((ref, key) async => const SupplierItemTerms(purchaseUnit: 'piece', netPriceCents: 1000, priceCurrency: 'EUR')),
      vatRatesProvider.overrideWith((ref) async => const []),
      itemVariantsProvider.overrideWith((ref, key) async => (read ?? (item) => item == 'shirt' ? const [_red, _blue] : const [])(key.itemId)),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
    ], retryReads: false),
  );
  await _settle(tester);
  return orders;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

const _variant = 'purchase-order-variant-0';

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await _settle(tester);
  await tester.tap(_key(key));
  await _settle(tester);
}

Future<void> _pick(WidgetTester tester, String key, String option) async {
  await _tap(tester, key);
  await tester.tap(find.textContaining(option).last);
  await _settle(tester);
}

/// Types a new order of six shirts at the supplier.
Future<void> _typeShirts(WidgetTester tester) async {
  await _tap(tester, 'purchase-order-new');
  await _pick(tester, 'purchase-order-supplier', 'Metro');
  await _pick(tester, 'purchase-order-item-0', 'Shirt');
  await tester.enterText(_key('purchase-order-qty-0'), '6');
  await tester.pump();
}

/// Opens the stored draft in its form.
Future<void> _edit(WidgetTester tester) async {
  await openOrder(tester, '2026-0001');
  await _tap(tester, 'purchase-order-edit-2026-0001');
}

/// A stored line of six shirts in the variant [id].
PurchaseOrderLineDraft _shirts(String id) => PurchaseOrderLineDraft(
  serviceId: 'shirt', description: 'Shirt', quantity: 6, unit: 'piece', unitPriceCents: 1000, variantId: id, saysVariant: true,
);

void main() {
  final l10n = AppLocalizationsEn();

  testWidgets('an item with sizes asks for the size, and the order names it', (tester) async {
    final orders = await _open(tester);
    await _typeShirts(tester);
    expect(_key(_variant), findsOneWidget);
    expect(find.text(l10n.purchaseOrderVariantLater), findsOneWidget, reason: 'it may stay open');
    await _pick(tester, _variant, 'Red');
    expect(find.text(l10n.purchaseOrderVariantLater), findsNothing);
    await _tap(tester, 'purchase-order-save');
    expect(orders.orders.single.lines.single.variantId, 'v-red');
    expect(orders.orders.single.lines.single.text, 'Shirt · Colour: Red');
    await openOrder(tester, '2026-0001');
    await _settle(tester);
    expect(find.text('Shirt · Colour: Red'), findsWidgets);
  });

  testWidgets('it may stay open, and another item empties it', (tester) async {
    final orders = await _open(tester);
    await _typeShirts(tester);
    await _pick(tester, _variant, 'Red');
    await _pick(tester, 'purchase-order-item-0', 'Mug');
    expect(_key(_variant), findsNothing);
    await _pick(tester, 'purchase-order-item-0', 'Shirt');
    expect(find.text(l10n.purchaseOrderVariantLater), findsOneWidget);
    await _tap(tester, 'purchase-order-save');
    expect(orders.orders.single.lines.single.variantId, isNull);
  });

  testWidgets('a variant out of use stays on the line that has it, and is not offered to another', (tester) async {
    final orders = await _open(tester, old: _shirts('v-old'));
    await _edit(tester);
    expect(find.textContaining('Colour: Grey'), findsWidgets);
    expect(find.text(l10n.purchaseOrderVariantGone), findsOneWidget);
    await _pick(tester, _variant, 'Blue');
    await _tap(tester, 'purchase-order-save');
    expect(orders.orders.single.lines.single.variantId, 'v-blue');
  });

  testWidgets('variants that cannot be read say so, the line keeps what it has, and "Try again" reads them', (tester) async {
    var down = true;
    final orders = await _open(tester, old: _shirts('v-red'), read: (_) => down ? throw StateError('unreached') : const [_red, _blue]);
    await _edit(tester);
    expect(find.textContaining('Colour: Red'), findsWidgets);
    expect(find.text(l10n.purchaseOrderVariantGone), findsNothing, reason: 'not known');
    down = false;
    await tester.ensureVisible(find.text(l10n.commonRetry));
    await tester.tap(find.text(l10n.commonRetry));
    await _settle(tester);
    expect(find.text(l10n.commonRetry), findsNothing);
    await _tap(tester, 'purchase-order-save');
    expect(orders.orders.single.lines.single.variantId, 'v-red');
  });

  test('the key goes only with a line that shows the choice', () {
    const plain = PurchaseOrderLineDraft(quantity: 1, unitPriceCents: 1, description: 'x');
    expect(plain.toJson().containsKey('variant_id'), isFalse);
    const open = PurchaseOrderLineDraft(quantity: 1, unitPriceCents: 1, description: 'x', saysVariant: true);
    expect(open.toJson(), containsPair('variant_id', null));
  });

  test('the paper names the variant beside the item, and a line without one is printed as before', () {
    PurchaseOrderLine line(int no, {String variant = '', String unit = ''}) => PurchaseOrderLine(
      lineNo: no,
      description: 'Shirt',
      variant: variant,
      unit: unit,
      quantity: 2,
      unitPriceCents: 900,
    );
    final data = purchaseOrderReportData(
      PurchaseOrder(
        id: 'o',
        reference: 'PO-1',
        supplierId: 's',
        supplierName: 'Metro',
        state: PurchaseOrderState.sent,
        currency: 'EUR',
        revision: 1,
        lines: [line(1, variant: 'Colour: Red', unit: 'piece'), line(2, variant: 'Colour: Blue'), line(3, unit: 'piece'), line(4)],
      ),
      supplier: null,
      format: (money: (m) => '$m', date: (d) => '$d', quantity: (q) => '$q', priced: (a, {required gross}) => a),
      issued: (on: DateTime(2026, 11, 4), by: 'Bar', chargesVat: true),
    );
    expect([for (final l in data['lines']! as List) (l as Map)['label']], [
      'Shirt · Colour: Red (piece)',
      'Shirt · Colour: Blue',
      'Shirt (piece)',
      'Shirt',
    ]);
  });

  test('a refused variant is said at the field of its line', () {
    final error = PostgrestException(message: 'x', details: jsonEncode({'field': 'lines[1].variant_id', 'reason': 'variant_unknown'}));
    expect(purchaseOrderRefusedFields(l10n, error), {'variant-1': l10n.purchaseOrderVariantUnknown});
  });
}
