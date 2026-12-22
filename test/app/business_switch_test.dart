// SPDX-License-Identifier: AGPL-3.0-or-later
//
// After a change of business nothing of the business before is offered as if
// it were the new one's: the form that copies a list waits for the new list,
// and every provider that lives on says it is reading again. An edit of the
// business's own row reads none of its lists again.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/commercial_terms_repository.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_order_page.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_orders_screen.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/screens/purchase_orders_app.dart';

/// The business [id], named [name].
Workspace _business(String id, {String name = 'Business'}) => Workspace(
  id: id,
  name: name,
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'CODE$id',
);

/// The session opens in ws-a.
class _InA extends ActiveWorkspaceId {
  @override
  Future<String?> build() async => 'ws-a';
}

/// A catalogue of its own for each business, named after it; the answer for
/// ws-b waits for [answerB]. Counts what it is asked.
class _Catalogues implements CommercialTermsRepository {
  final answerB = Completer<void>();
  final asked = <String>[];

  @override
  Future<List<ServiceItem>> fetchServices(String workspaceId, {bool includeInactive = false}) async {
    asked.add(workspaceId);
    if (workspaceId == 'ws-b') await answerB.future;
    return [
      ServiceItem(
        id: 'item-$workspaceId',
        workspaceId: workspaceId,
        name: 'Item of $workspaceId',
        priceCents: 100,
        active: true,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('a new purchase order after a change of business offers the items of the new one only', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final suppliers = FakeSupplierRepository();
    await suppliers.save('ws-b', const SupplierDraft(name: 'Alpha'));
    final catalogues = _Catalogues();
    await tester.pumpWidget(
      purchaseOrdersApp([
        activeWorkspaceIdProvider.overrideWith(_InA.new),
        myWorkspacesProvider.overrideWith((ref) async => [_business('ws-a'), _business('ws-b')]),
        myMemberProvider.overrideWith((ref) async => null),
        myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases}),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        purchaseOrderRepositoryProvider.overrideWithValue(
          FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => DateTime(2026, 11, 4)),
        ),
        commercialTermsProvider.overrideWithValue(catalogues),
        vatRatesProvider.overrideWith((ref) async => const []),
        pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece')]),
      ]),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(PurchaseOrdersScreen)));
    // Any page of ws-a read its items; they live on.
    await container.read(servicesProvider.future);

    container.read(activeWorkspaceIdProvider.notifier).activate('ws-b');
    GoRouter.of(tester.element(find.byType(PurchaseOrdersScreen))).go('/money/purchase-orders/new');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(PurchaseOrderPage), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-order-form')), findsNothing, reason: 'the items of ws-b are not there yet');

    catalogues.answerB.complete();
    await tester.pumpAndSettle();
    final picker = find.byKey(const ValueKey('purchase-order-item-0'));
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(find.text('Item of ws-b'), findsWidgets);
    expect(find.text('Item of ws-a'), findsNothing);
  });
}
