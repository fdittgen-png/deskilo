// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who sees what an item costs: the form for goods, opened as the pages open it, reads a buying price only for somebody who
// may name prices and see the finances.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show allServicesProvider, vatRatesProvider;
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_item_form_open.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'stock_item_uses_app.dart';
import 'stock_items_fakes.dart';

/// The stock settings of the wine, with one supplier's price that counts how often it is read.
class _Priced extends FakeItemConfig {
  int read = 0;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => FakeItemConfig.wine;

  @override
  Future<List<SupplierItemMapping>> mappings(String workspaceId) async {
    read++;
    return const [
      SupplierItemMapping(id: 'm-1', revision: 1, supplierId: 's-1', itemId: 'i-Wine', variantId: null, articleRef: 'A-1', purchaseUnit: null, active: true, terms: MappingTerms(netPriceCents: 400, priceCurrency: 'EUR')),
    ];
  }
}

/// The groups of a shop whose wine is in Drinks, with a margin of half its cost.
class _Groups extends UsesShop {
  _Groups() {
    this.group = 'g-drinks'; // not the group of tests of the same name
    drinks = usesDrinks(const {'target_margin_bps': 5000, 'price_rounding': '0.10'});
  }
}

/// Opens the form of the wine as its page does, for a person who holds [more] beside the rights to the stock.
Future<_Priced> _open(WidgetTester tester, Set<WorkspacePermission> more) async {
  final money = DemoMoney()..services.add(const ServiceItem(id: 'i-Wine', workspaceId: 'ws-1', name: 'Wine', priceCents: 1500, active: true, stockable: true));
  final config = _Priced();
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
  await pumpApp(
    tester,
    Consumer(
      builder: (context, ref, _) {
        ref
          ..watch(currentWorkspaceProvider)
          ..watch(allServicesProvider);
        return Scaffold(
          body: TextButton(
            key: const ValueKey('open'),
            onPressed: () => StockItemForms.openItem(context, ref, workspaceId: 'ws-1', itemId: 'i-Wine'),
            child: const Text('open'),
          ),
        );
      },
    ),
    size: const Size(390, 900),
    overrides: [
      ...standardTestOverrides(money: money, workspace: workspace),
      vatRatesProvider.overrideWith((ref) async => const [VatRate(id: 'r-std', label: 'Standard', percent: 20, isDefault: true)]),
      stockConfigCommandsProvider.overrideWithValue(config),
      stockRegistryProvider.overrideWithValue(FakeItemRegistry(money: money)),
      itemGroupsProvider.overrideWithValue(_Groups()),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.viewStock, WorkspacePermission.manageStock, ...more}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement, WorkspaceFeature.stockItemGroups}),
    ],
  );
  await settleStock(tester);
  await tester.tap(usesKey('open'));
  await settleStock(tester);
  expect(usesKey('stock-new-item-price'), findsOneWidget);
  return config;
}

void main() {
  for (final (name, more) in [
    ('the finances', {WorkspacePermission.manageServices}),
    ('the prices', {WorkspacePermission.viewFinances}),
  ]) {
    testWidgets('without the right to $name no buying price is read, and nothing says that there is one', (tester) async {
      final config = await _open(tester, more);
      expect(config.read, 0);
      expect(usesKey('stock-item-cost'), findsNothing);
      expect(usesKey('stock-item-price-from'), findsNothing);
      expect(usesKey('stock-item-price-use'), findsNothing);
      expect(usesKey('stock-item-form-group-only'), findsNothing);
    });
  }

  testWidgets('with both rights the buying price is read and the proposal stands under the price', (tester) async {
    final config = await _open(tester, {WorkspacePermission.manageServices, WorkspacePermission.viewFinances});
    expect(config.read, 1);
    expect(usesKey('stock-item-price-from'), findsOneWidget);
  });
}
