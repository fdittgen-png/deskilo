// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The suppliers open for whoever buys: their address, the way a refusal offers to them and the links the money pages draw
// ask for "Supplies from expenses" or "Purchases", as the server does.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/page_opening.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/presentation/screens/money_view_data.dart';
import 'package:deskilo/features/money/presentation/screens/suppliers_screen.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';
import '../helpers/pump_app.dart';

const _supplies = WorkspaceFeature.supplyExpenses;
const _purchases = WorkspaceFeature.purchases;

void main() {
  for (final (off, opens) in const [
    ({_supplies}, true),
    ({_purchases}, true),
    ({_supplies, _purchases}, false),
  ]) {
    final without = off.map((f) => f.name).join(' and ');

    testWidgets('without $without the address of the suppliers ${opens ? 'opens' : 'is closed'}', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...standardTestOverrides(),
            enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet().difference(off)),
            myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
          ],
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go(Routes.moneySuppliers);
      await tester.pumpAndSettle();
      expect(find.byType(SuppliersScreen), opens ? findsOneWidget : findsNothing);
    });

    testWidgets('without $without the pages ${opens ? 'offer' : 'offer no'} way to the suppliers', (tester) async {
      late bool offered;
      late MoneyViewData gates;
      await pumpApp(
        tester,
        Consumer(
          builder: (context, ref, _) {
            offered = pageOpens(context, Routes.moneySuppliers);
            gates = MoneyViewData.gates(ref);
            return const SizedBox.shrink();
          },
        ),
        overrides: [
          ...standardTestOverrides(),
          enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet().difference(off)),
          myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
        ],
      );
      await tester.pumpAndSettle();
      expect((offered, gates.suppliersOn, gates.supplierRecordOn, gates.customerLookupOn), (opens, opens, opens, opens));
    });
  }

  testWidgets('without the right no page offers a way to the suppliers, whatever is switched on', (tester) async {
    late bool offered;
    late MoneyViewData gates;
    await pumpApp(
      tester,
      Consumer(
        builder: (context, ref, _) {
          offered = pageOpens(context, Routes.moneySuppliers);
          gates = MoneyViewData.gates(ref);
          return const SizedBox.shrink();
        },
      ),
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewMyMoney}),
      ],
    );
    await tester.pumpAndSettle();
    expect((offered, gates.suppliersOn, gates.supplierRecordOn, gates.customerLookupOn), (false, false, false, false));
  });
}
