// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3070 — Only permitted users with Purchases enabled reach the supplier-scoped payables.

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_balance_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/screens/suppliers_desk.dart';
import 'package:deskilo/features/money/presentation/screens/suppliers_screen.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_balance_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _workspace = Workspace(
  id: 'ws',
  name: 'Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

PayableRow _row(String id, String supplier, int remaining) => PayableRow(
  obligation: PurchaseObligation(
    id: id,
    purchaseId: 'purchase-$id',
    creditorKind: CreditorKind.supplier,
    creditorId: supplier,
    amountCents: 1000,
    currency: 'EUR',
    appliedCents: 0,
    remainingCents: remaining,
  ),
  purchase: PurchaseSummary(
    id: 'purchase-$id',
    kind: PurchaseKind.bill,
    state: PurchaseState.approved,
    category: '',
    reference: id,
    currency: 'EUR',
    grossCents: 1000,
  ),
);

/// Shows the record of a supplier owed for forty bills in a window of [size], as a page or beside a table.
Future<void> _pumpLongRecord(WidgetTester tester, Size size, {required bool beside}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final suppliers = FakeSupplierRepository();
  final supplier = await suppliers.save('ws', const SupplierDraft(name: 'ACME'));
  final purchases = FakePurchaseRepository()
    ..payables.addAll([for (var i = 10; i < 50; i++) _row('b$i', supplier, 400)]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentWorkspaceProvider.overrideWith((ref) async => _workspace),
        myMemberProvider.overrideWith((ref) async => null),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases}),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        purchaseRepositoryProvider.overrideWithValue(purchases),
        supplierBalanceRepositoryProvider.overrideWithValue(
          FakeSupplierBalanceRepository(workspaceId: 'ws', purchases: purchases),
        ),
        memberLabelsProvider.overrideWithValue({}),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Align(
          alignment: Alignment.topRight,
          child: SizedBox(
            width: beside ? 420 : null,
            child: SupplierRecord(
              workspaceId: 'ws',
              supplierId: supplier,
              held: const {'managePurchases'},
              onClose: beside ? () {} : null,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (size, beside) in [
    (const Size(390, 844), false),
    (const Size(1366, 768), true),
    (const Size(1920, 1080), true),
  ]) {
    testWidgets('a supplier owed for many bills scrolls to the last at ${size.width.toInt()}', (tester) async {
      await _pumpLongRecord(tester, size, beside: beside);
      expect(tester.takeException(), isNull);
      final last = find.byType(ListTile).last;
      expect(last.hitTestable(), findsNothing, reason: 'the list is longer than the window');
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      expect(last.hitTestable(), findsOneWidget);
    });
  }

  testWidgets(
    'balance is not read when purchases are off or permission is missing',
    (tester) async {
      final suppliers = FakeSupplierRepository();
      final supplier = await suppliers.save(
        'ws',
        const SupplierDraft(name: 'ACME'),
      );
      final purchases = FakePurchaseRepository();
      var reads = 0;
      for (final (features, permissions) in [
        (
          {WorkspaceFeature.supplyExpenses},
          {WorkspacePermission.managePurchases},
        ),
        (
          {WorkspaceFeature.purchases, WorkspaceFeature.supplyExpenses},
          <WorkspacePermission>{},
        ),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              currentWorkspaceProvider.overrideWith((ref) async => _workspace),
              myMemberProvider.overrideWith((ref) async => null),
              myPermissionsProvider.overrideWithValue(permissions),
              enabledFeaturesSyncProvider.overrideWithValue(features),
              supplierRepositoryProvider.overrideWithValue(suppliers),
              purchaseRepositoryProvider.overrideWithValue(purchases),
              supplierBalancesProvider('ws').overrideWith((ref) async {
                reads++;
                return [];
              }),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: SuppliersScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('supplier-payables-$supplier')),
          findsNothing,
        );
      }
      expect(reads, 0);
    },
  );

  testWidgets('"This comes back regularly" on a supplier\'s own page opens the form for that supplier, and its running contract '
      'opens instead of a second one', (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final suppliers = FakeSupplierRepository();
    final supplier = await suppliers.save('ws', const SupplierDraft(name: 'ACME'));
    final purchases = FakePurchaseRepository();
    final money = DemoMoney();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentWorkspaceProvider.overrideWith((ref) async => _workspace),
          myMemberProvider.overrideWith((ref) async => null),
          myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases}),
          enabledFeaturesSyncProvider.overrideWithValue({
            WorkspaceFeature.purchases,
            WorkspaceFeature.supplyExpenses,
            WorkspaceFeature.scheduledExpenses,
          }),
          supplierRepositoryProvider.overrideWithValue(suppliers),
          purchaseRepositoryProvider.overrideWithValue(purchases),
          expenseRepositoryProvider.overrideWithValue(money.expenses),
          supplierBalanceRepositoryProvider.overrideWithValue(
            FakeSupplierBalanceRepository(workspaceId: 'ws', purchases: purchases),
          ),
          memberLabelsProvider.overrideWithValue({}),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: GoRouter(
            initialLocation: '/supplier',
            routes: [
              GoRoute(
                path: '/supplier',
                builder: (_, _) => Consumer(
                  builder: (context, ref, _) {
                    ref.watch(currentWorkspaceProvider); // as in the app: the business is read before anybody presses
                    return SupplierRecord(workspaceId: 'ws', supplierId: supplier, held: const {'managePurchases'});
                  },
                ),
              ),
              GoRoute(
                path: '/money/recurring-costs/:id',
                builder: (_, state) => Text('contract ${state.pathParameters['id']}'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> press(String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await press('supplier-recurring');
    expect(find.descendant(of: find.byKey(const ValueKey('schedule-title')), matching: find.text('ACME')), findsOneWidget);
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('schedule-amount')), matching: find.byType(EditableText)),
      '24.99',
    );
    await press('schedule-submit');
    final saved = money.expenseSchedules.single;
    expect((saved.supplierId, saved.amountCents), (supplier, 2499));
    await press('supplier-recurring');
    await press('recurring-match-${saved.contractId}');
    expect(find.text('contract ${saved.contractId}'), findsOneWidget);
    expect(money.expenseSchedules, hasLength(1));
  });

  testWidgets('supplier balance opens only that supplier’s payables', (
    tester,
  ) async {
    final suppliers = FakeSupplierRepository();
    final supplier = await suppliers.save(
      'ws',
      const SupplierDraft(name: 'ACME'),
    );
    final other = await suppliers.save(
      'ws',
      const SupplierDraft(name: 'Other'),
    );
    final purchases = FakePurchaseRepository()
      ..payables.addAll([
        _row('partial', supplier, 400),
        _row('settled', supplier, 0),
        _row('other', other, 800),
      ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentWorkspaceProvider.overrideWith((ref) async => _workspace),
          myMemberProvider.overrideWith((ref) async => null),
          myPermissionsProvider.overrideWithValue({
            WorkspacePermission.managePurchases,
          }),
          enabledFeaturesSyncProvider.overrideWithValue({
            WorkspaceFeature.purchases,
            WorkspaceFeature.supplyExpenses,
          }),
          supplierRepositoryProvider.overrideWithValue(suppliers),
          purchaseRepositoryProvider.overrideWithValue(purchases),
          supplierBalanceRepositoryProvider.overrideWithValue(
            FakeSupplierBalanceRepository(
              workspaceId: 'ws',
              purchases: purchases,
            ),
          ),
          memberLabelsProvider.overrideWithValue({}),
        ],
        // #3615 — a supplier opens at its address, its payables a page.
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: GoRouter(
            initialLocation: '/money/suppliers',
            routes: [
              GoRoute(
                path: '/money/suppliers',
                builder: (_, _) => const SuppliersScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (_, state) => SupplierRecord(
                      workspaceId: 'ws',
                      supplierId: state.pathParameters['id']!,
                      held: const {'managePurchases'},
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('supplier-payables-$supplier')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('payable-partial')), findsOneWidget);
    expect(find.byKey(const ValueKey('payable-settled')), findsNothing, reason: 'a paid bill is under its own heading');
    await tester.ensureVisible(find.byKey(const ValueKey('payables-paid')));
    await tester.tap(find.byKey(const ValueKey('payables-paid')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('payable-settled')), findsOneWidget);
    expect(find.byKey(const ValueKey('payable-other')), findsNothing);
  });
}
