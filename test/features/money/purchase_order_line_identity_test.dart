// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5226 -- an order line that names a catalogue item carries the item's identity: it is described as the item unless the
// person typed a description (another item replaces only the description it was given), and its VAT is undecided until a
// rate or "No VAT" is picked on purpose: an untouched line is never read as no VAT. At a phone (390) and a desk (1440).
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/purchase_orders_app.dart';

final _en = AppLocalizationsEn();

const _workspace = Workspace(id: 'ws', name: 'Space', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'x', vatRegime: 'vat_registered');

const _items = [
  ServiceItem(id: 'beans', workspaceId: 'ws', name: 'Coffee beans', priceCents: 1890, active: true),
  ServiceItem(id: 'cups', workspaceId: 'ws', name: 'Cups', priceCents: 100, active: true),
];

Future<FakePurchaseOrderRepository> _open(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final suppliers = FakeSupplierRepository();
  await suppliers.save('ws', const SupplierDraft(name: 'Alpha'));
  final orders = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => DateTime(2026, 11, 4));
  await tester.pumpWidget(
    purchaseOrdersApp([
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      myMemberProvider.overrideWith((ref) async => null),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
      servicesProvider.overrideWith((ref) async => _items),
      pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece'), LineUnit(code: 'kg')]),
      vatRatesProvider.overrideWith((ref) async => const [VatRate(id: 'r-red', label: 'Reduced', percent: 5.5)]),
    ]),
  );
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('purchase-order-new')));
  await _settle(tester);
  return orders;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _pick(WidgetTester tester, String key, String option) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(option).last);
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField))).controller!.text;

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('purchase-order-save')));
  await tester.tap(find.byKey(const ValueKey('purchase-order-save')));
  await _settle(tester);
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 2400)), ('desk', const Size(1440, 2400))]) {
    group('on a $name', () {
      testWidgets('a line that names an item is described as the item; another item replaces it, a typed description stays', (tester) async {
        await _open(tester, size);
        await _pick(tester, 'purchase-order-item-0', 'Coffee beans');
        await _settle(tester);
        expect(find.byKey(const ValueKey('purchase-order-desc-0')), findsNothing, reason: 'the item says it all until the person opens it');
        await tester.ensureVisible(find.byKey(const ValueKey('purchase-order-describe-0')));
        await tester.tap(find.byKey(const ValueKey('purchase-order-describe-0')));
        await _settle(tester);
        expect(_text(tester, 'purchase-order-desc-0'), 'Coffee beans');
        await _pick(tester, 'purchase-order-item-0', 'Cups');
        await _settle(tester);
        expect(_text(tester, 'purchase-order-desc-0'), 'Cups', reason: 'the description it was given gives way');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-desc-0')), 'Cups, white, box of 12');
        await _pick(tester, 'purchase-order-item-0', 'Coffee beans');
        await _settle(tester);
        expect(_text(tester, 'purchase-order-desc-0'), 'Cups, white, box of 12', reason: 'what the person typed is kept');
        expect(_text(tester, 'purchase-order-price-0'), isEmpty, reason: 'the retail price is never a purchase price');
        expect(tester.takeException(), isNull);
      });

      testWidgets('an untouched VAT is undecided, refused at save; "No VAT" picked on purpose saves as none', (tester) async {
        final orders = await _open(tester, size);
        final saved = orders.orders.length;
        await _pick(tester, 'purchase-order-supplier', 'Alpha');
        await _pick(tester, 'purchase-order-item-0', 'Coffee beans');
        await _settle(tester);
        await tester.enterText(find.byKey(const ValueKey('purchase-order-qty-0')), '6');
        await tester.enterText(find.byKey(const ValueKey('purchase-order-price-0')), '12,50');
        expect(find.descendant(of: find.byKey(const ValueKey('purchase-order-vat-0')), matching: find.text(_en.masterDataVatUndecided)), findsOneWidget);
        expect(find.descendant(of: find.byKey(const ValueKey('purchase-order-vat-0')), matching: find.text(_en.masterDataNoVat)), findsNothing);
        await _save(tester);
        expect(find.text(_en.purchaseOrderVatUndecided), findsOneWidget, reason: 'said under the field');
        expect(orders.orders.length, saved, reason: 'nothing is saved');
        await _pick(tester, 'purchase-order-vat-0', _en.masterDataNoVat);
        await _save(tester);
        expect(orders.orders.length, saved + 1);
        final line = orders.orders.last.lines.single;
        expect((line.serviceId, line.description, line.vatRatePercent, line.vatRateId), ('beans', 'Coffee beans', null, null));
        expect(tester.takeException(), isNull);
      });
    });
  }

  test('a new line names its VAT or "No VAT" on purpose; a stored line is decided', () {
    PurchaseOrderDraft draft({bool decided = true, String? rate}) => PurchaseOrderDraft(
      supplierId: 's',
      lines: [PurchaseOrderLineDraft(quantity: 1, unitPriceCents: 100, description: 'x', vatDecided: decided, vatRateId: rate)],
    );
    expect(draft(decided: false).problems, contains(PurchaseOrderProblem.lineVatUndecided));
    expect(draft(decided: false, rate: 'r-red').problems, isNot(contains(PurchaseOrderProblem.lineVatUndecided)));
    expect(draft().problems, isEmpty, reason: '"No VAT" chosen, or a line already stored');
    expect(draft(decided: false).lines.single.toJson().containsKey('vat_decided'), isFalse, reason: 'the server is sent nothing of it');
  });
}
