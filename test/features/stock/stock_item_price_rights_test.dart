// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who sees what an item costs: the form for goods, opened as the pages open it, reads a buying price only for somebody who
// may name prices and see the finances.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show allServicesProvider, vatRatesProvider;
import 'package:deskilo/features/stock/domain/item_example.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_item_form_open.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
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

  /// Whether the buying prices cannot be read.
  bool costsFail = false;

  /// The draft the example was asked for last.
  Map<String, Object?>? asked;

  @override
  Future<ItemExample?> itemExample(String workspaceId, Map<String, Object?> draft) async {
    asked = draft;
    return const ItemExample(lines: [ItemExampleLine(arrives: false, quantity: '1', unit: 'piece', stock: '9', amountMinor: 700)]);
  }

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => FakeItemConfig.wine;

  @override
  Future<List<SupplierItemMapping>> mappings(String workspaceId) async {
    read++;
    if (costsFail) throw StateError('no connection');
    return const [
      SupplierItemMapping(id: 'm-1', revision: 1, supplierId: 's-1', itemId: 'i-Wine', variantId: null, articleRef: 'A-1', purchaseUnit: null, active: true, terms: MappingTerms(netPriceCents: 400, priceCurrency: 'EUR')),
    ];
  }
}

/// The groups of a shop whose wine is in Drinks, with a margin of half its cost.
class _Groups extends UsesShop {
  _Groups({bool boughtWithVat = false, bool margin = true}) {
    this.group = 'g-drinks'; // not the group of tests of the same name
    drinks = usesDrinks({if (margin) ...{'target_margin_bps': 5000, 'price_rounding': '0.10'}, if (boughtWithVat) groupParamPurchaseVat: 'r-std'});
  }
}

/// The reorder points of the shop, one of them the wine's; it counts how often they are read.
class _Points implements StockReorder {
  int read = 0;

  @override
  Future<List<StockReorderPoint>> points(String workspaceId) async {
    read++;
    return [StockReorderPoint(id: 'r-1', revision: 1, itemId: 'i-Wine', siteId: 'p-MAIN', reorderPoint: ExactQuantity.parse('4'), active: true)];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The shop, which charges VAT as [regime] says.
FakeWorkspaceRepository _shop(String regime) {
  final shop = FakeWorkspaceRepository.withWorkspace();
  shop.workspaces[0] = shop.workspaces[0].copyWith(vatRegime: regime);
  return shop;
}

/// What the proposal says it was worked out from.
String _from(WidgetTester tester) => tester.widget<Text>(usesKey('stock-item-price-from')).data!;

/// Opens the form of the wine as its page does, for a person who holds [more] beside the rights to the stock, or beside the one
/// to look at it where they may not [changeStock]. With [reorder] the business says when it
/// orders again; [boughtWithVat] names the rate its goods are bought at. A
/// [newItem] opens the form for one that is not stored yet; [groups] stands for the groups of the shop.
Future<_Priced> _open(WidgetTester tester, Set<WorkspacePermission> more, {bool changeStock = true, _Points? reorder, FakeWorkspaceRepository? of, bool boughtWithVat = false, bool newItem = false, _Groups? groups, bool groupsOn = true, bool costsFail = false}) async {
  final money = DemoMoney()..services.add(const ServiceItem(id: 'i-Wine', workspaceId: 'ws-1', name: 'Wine', priceCents: 1500, active: true, stockable: true));
  final config = _Priced()..costsFail = costsFail;
  final workspace = of ?? _shop('vat_registered');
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
            onPressed: () => newItem ? StockItemForms.openNew(context, ref, 'ws-1') : StockItemForms.openItem(context, ref, workspaceId: 'ws-1', itemId: 'i-Wine'),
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
      itemGroupsProvider.overrideWithValue(groups ?? _Groups(boughtWithVat: boughtWithVat)),
      if (reorder != null) stockReorderProvider.overrideWithValue(reorder),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.viewStock, if (changeStock) WorkspacePermission.manageStock, ...more}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement, if (groupsOn) WorkspaceFeature.stockItemGroups, if (reorder != null) WorkspaceFeature.stockReorder}),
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

  testWidgets('the form its page opens shows the example, and sends the buying price only for whoever sees the finances', (tester) async {
    for (final may in [true, false]) {
      final config = await _open(tester, {WorkspacePermission.manageServices, if (may) WorkspacePermission.viewFinances});
      await tester.pump(const Duration(milliseconds: 500));
      await settleStock(tester);
      expect(tester.widget<Text>(usesKey('stock-item-example-0')).data, contains('7.00'));
      expect(config.asked, containsPair('item_id', 'i-Wine'));
      expect(config.asked?['cost'], may ? {'minor': 400, 'num': 1, 'den': 1} : null);
      expect(config.asked!.containsKey('cost'), may);
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final (name, groupsOn) in [('whose group names no margin', true), ('in a business without groups', false)]) {
    testWidgets('an item $name sends its buying price for the example, and only for whoever sees the finances', (tester) async {
      for (final may in [true, false]) {
        final config = await _open(tester, {WorkspacePermission.manageServices, if (may) WorkspacePermission.viewFinances}, groups: _Groups(margin: false), groupsOn: groupsOn);
        await tester.pump(const Duration(milliseconds: 500));
        await settleStock(tester);
        expect(config.read, may ? 1 : 0);
        expect(config.asked!.containsKey('cost'), may);
        if (may) expect(config.asked!['cost'], {'minor': 400, 'num': 1, 'den': 1});
        expect(usesKey('stock-item-cost'), findsNothing, reason: 'nobody is asked for a cost without a margin');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('without groups the VAT an item is bought with is a part of its cost where the business gets none back', (tester) async {
    final config = await _open(tester, {WorkspacePermission.manageServices, WorkspacePermission.viewFinances}, of: _shop('not_subject'), groups: _Groups()..effectiveOf = const {groupParamPurchaseVat: EffectiveParam(value: 'r-std', source: 'item')}, groupsOn: false);
    await tester.pump(const Duration(milliseconds: 500));
    await settleStock(tester);
    expect(config.asked!['cost'], {'minor': 480, 'num': 1, 'den': 1});
  });

  testWidgets('a buying price that cannot be read is left out of the example and is never a zero', (tester) async {
    final config = await _open(tester, {WorkspacePermission.manageServices, WorkspacePermission.viewFinances}, groupsOn: false, costsFail: true);
    await tester.pump(const Duration(milliseconds: 500));
    await settleStock(tester);
    expect(config.read, 1);
    expect(config.asked, isNot(contains('cost')));
    expect(usesKey('stock-item-example-0'), findsOneWidget);
  });

  testWidgets('the reorder point is read and shown only for whoever may change the stock', (tester) async {
    for (final may in [false, true]) {
      final points = _Points();
      await _open(tester, {WorkspacePermission.manageServices}, changeStock: may, reorder: points);
      final point = usesKey('stock-item-form-reorder-point-p-MAIN');
      expect(point, may ? findsOneWidget : findsNothing);
      expect(points.read, may ? 1 : 0);
      if (may) expect(tester.widget<EditableText>(find.descendant(of: point, matching: find.byType(EditableText))).controller.text, '4');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the form of a new item has a reorder point only for whoever may change the stock', (tester) async {
    for (final may in [false, true]) {
      await _open(tester, {WorkspacePermission.manageServices}, changeStock: may, reorder: _Points(), newItem: true);
      expect(usesKey('stock-item-form-reorder-point-p-MAIN'), may ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('another group chosen in the form its page opens says what the move changes', (tester) async {
    final shop = _Groups()
      ..moveOf = (_) => const GroupAssigned(applied: false, affected: 1, skipped: [], unchanged: false, rows: [
        GroupPreviewRow(itemId: 'i-Wine', item: 'Wine', parameter: 'min_age', effect: ItemGroupEffect.changes, oldValue: 18),
      ]);
    await _open(tester, {WorkspacePermission.manageServices}, groups: shop);
    expect(usesKey('stock-item-form-group-move'), findsNothing);
    await usesChoose(tester, 'stock-item-form-group', usesEn.itemGroupAssignNone);
    expect(find.text(usesEn.stockItemGroupMoveChanges(1)), findsOneWidget);
  });

  testWidgets('a business that becomes registered for VAT is proposed a price by what it is now', (tester) async {
    final shop = _shop('not_subject');
    await _open(tester, {WorkspacePermission.manageServices, WorkspacePermission.viewFinances}, of: shop, boughtWithVat: true);
    expect(_from(tester), contains('4.80'), reason: 'without registration the VAT of the supplier is part of the cost');
    expect(_from(tester), isNot(contains('20%')));
    final form = tester.element(usesKey('stock-new-item-price'));
    Navigator.of(form).pop();
    await settleStock(tester);

    shop.workspaces[0] = shop.workspaces[0].copyWith(vatRegime: 'vat_registered');
    ProviderScope.containerOf(tester.element(usesKey('open'))).invalidate(myWorkspacesProvider);
    await settleStock(tester);
    await usesTap(tester, 'open');
    expect(_from(tester), allOf(contains('4.00'), contains('20%')));
  });
}
