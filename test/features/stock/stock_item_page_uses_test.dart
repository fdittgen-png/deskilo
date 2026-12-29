// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of an item shows every use with its stored values, and "Change" opens the one form at that use.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/presentation/stock_item_view.dart';
import 'package:deskilo/features/stock/providers/item_composition_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'one_item_server.dart';
import 'stock_item_uses_app.dart';

/// The server of one item, which also answers what the item's page reads.
class _PageShop extends UsesShop {
  /// Whether the stock settings can be read.
  bool readable = true;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => readable ? super.item(workspaceId, itemId) : throw StateError('not read');

  @override
  Future<StockHomes> homes(String workspaceId, List<String> itemIds) async => (items: const <String, String>{}, variants: const <String, String>{});

  @override
  Future<List<StockPlaceConfig>> places(String workspaceId) async => sites;

  /// The sites of the business.
  List<StockPlaceConfig> sites = const [];
}

/// The reorder points of the business: one, of four, for the item.
class _Points implements StockReorder {
  @override
  Future<List<StockReorderPoint>> points(String workspaceId) async => [
    StockReorderPoint(id: 'p-1', revision: 1, itemId: 'i-1', siteId: 's-1', reorderPoint: ExactQuantity.parse('4'), active: true),
  ];

  @override
  Future<List<StockLowRow>> low(String workspaceId, {String? siteId}) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A box of six with its own price and its code, on an item that is sold and not bought, followed by batch for 30 days.
const _packed = StockItemConfig(
  itemId: 'i-1', revision: 1, stockable: true, purchasable: false, sellable: true, inventoryUnit: 'piece', tracking: 'lot', shelfLifeDays: 30,
  units: [StockUnitDraft(unit: 'box', factorNum: 6, factorDen: 1, priceCents: 8000)],
  codes: [StockCodeDraft(code: '4006381333931', kind: 'gtin', unit: 'box')],
);

/// The service the item is.
const _shirt = ServiceItem(id: 'i-1', workspaceId: 'ws-1', name: 'Shirt', priceCents: 1500, active: true);

/// Shows the page of the item over [shop], for a member who holds [held].
Future<void> _page(WidgetTester tester, _PageShop shop, {Size size = const Size(390, 844), Set<WorkspacePermission> held = const {WorkspacePermission.viewStock, WorkspacePermission.manageStock, WorkspacePermission.manageServices}}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: StockItemView(
        workspaceId: 'ws-1',
        itemId: 'i-1',
        rows: [StockRegistryRow(itemId: 'i-1', itemName: 'Shirt', unit: 'piece', priceCents: 1500, onHand: ExactQuantity.parse('7'))],
        service: _shirt,
        services: const [],
      ),
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(money: DemoMoney()..services.add(_shirt)),
      stockConfigCommandsProvider.overrideWithValue(shop),
      stockRegistryProvider.overrideWithValue(shop),
      itemGroupsProvider.overrideWithValue(shop),
      itemCompositionsProvider.overrideWithValue(OneItemCompositions()),
      stockReorderProvider.overrideWithValue(_Points()),
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.stockManagement, WorkspaceFeature.stockItemGroups, WorkspaceFeature.stockLots, WorkspaceFeature.stockRecipes, WorkspaceFeature.stockReorder,
      }),
    ],
  );
  await settleStock(tester);
}

/// Every text inside the section of [use] on the page.
String _said(WidgetTester tester, String use) => [
  for (final t in tester.widgetList<Text>(find.descendant(of: usesKey('stock-item-section-use-$use'), matching: find.byType(Text)))) t.data ?? '',
].join(' | ');

/// Whether the focus stands inside what [key] names.
bool _focusIn(String key) {
  final at = FocusManager.instance.primaryFocus?.context;
  if (at == null) return false;
  final wanted = usesKey(key).evaluate().single;
  var inside = at == wanted;
  at.visitAncestorElements((e) {
    inside = inside || e == wanted;
    return !inside;
  });
  return inside;
}

/// Whether what has the focus stands wholly on the screen; a long use may reach beyond it.
bool _focusSeen(WidgetTester tester) {
  final at = FocusManager.instance.primaryFocus!.rect;
  final screen = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  return at.height > 0 && screen.contains(at.topLeft) && at.bottom <= screen.bottom;
}

void main() {
  testWidgets('the page shows how an item is packed, and Change opens the form there', (tester) async {
    await _page(tester, _PageShop()..held = _packed);
    expect(_said(tester, 'packs'), allOf(contains('6'), contains('80'), contains('4006381333931')));
    await usesTap(tester, 'stock-item-change-packs');
    await settleStock(tester);
    expect(_focusSeen(tester), isTrue);
    expect(_focusIn('stock-item-form-at-packs'), isTrue);
  });

  testWidgets('every use says its values, or in one word that it is not on', (tester) async {
    await _page(tester, _PageShop()..held = _packed);
    expect(_said(tester, 'sell'), contains('15'));
    expect(_said(tester, 'buy'), contains(usesEn.itemGroupNo));
    expect(_said(tester, 'keep'), allOf(contains(usesEn.stockRegistryHomeNone), contains('4')));
    expect(_said(tester, 'lots'), allOf(contains(usesEn.stockEditTrackingLot), contains('30')));
  });

  testWidgets('the page says where a value comes from', (tester) async {
    final shop = _PageShop()
      ..held = _packed
      ..drinks = usesDrinks(const {'tracking': 'lot', 'shelf_life_days': 20, 'target_margin_bps': 4000})
      ..group = 'g-drinks'
      ..effectiveOf = const {
        'inventory_unit': EffectiveParam(value: 'kg', source: 'group', group: 'Goods'),
        'default_sale_unit': EffectiveParam(value: 'box', source: 'item'),
        'tracking': EffectiveParam(value: 'lot', source: 'group', group: 'Drinks'),
        'shelf_life_days': EffectiveParam(value: 30, source: 'item'),
      };
    await _page(tester, shop);
    expect(_said(tester, 'lots'), allOf(contains(usesEn.itemGroupFrom('Drinks')), contains(usesEn.itemGroupOwn)));
    expect(_said(tester, 'keep'), contains(usesEn.itemGroupFrom('Goods')), reason: 'the group above speaks where the nearer one is silent');
    expect(_said(tester, 'sell'), isNot(contains(usesEn.itemGroupOwn)), reason: 'no group says anything of the unit it is sold in');
    expect(_said(tester, 'sell'), isNot(contains('40')), reason: 'the margin is not for whoever may not see the finances');
    await tester.pumpWidget(const SizedBox());
    await _page(tester, shop, held: const {WorkspacePermission.viewStock, WorkspacePermission.manageServices, WorkspacePermission.viewFinances});
    expect(_said(tester, 'sell'), contains('40'), reason: 'the margin of the group works out the price');
  });

  for (final width in [390.0, 1024.0]) {
    for (final place in ['sell', 'buy', 'keep', 'lots', 'packs', 'variants', 'components']) {
      testWidgets('at $width px Change of $place opens the form there with the focus', (tester) async {
        await _page(tester, _PageShop()..held = _packed, size: Size(width, 844));
        await usesTap(tester, 'stock-item-change-$place');
        await settleStock(tester);
        expect(_focusSeen(tester), isTrue);
        expect(_focusIn('stock-item-form-at-$place'), isTrue);
      });
    }
  }

  testWidgets('Change of keep opens the form where the reorder point stands, with the value the page shows', (tester) async {
    const site = StockPlaceConfig(id: 's-1', revision: 1, kind: 'warehouse', code: 'S', name: 'Shop', barcode: null, parentId: null, active: true, virtual: false, addressPath: 'S');
    await _page(tester, _PageShop()..held = _packed..sites = const [site]);
    expect(_said(tester, 'keep'), contains('4'));
    await usesTap(tester, 'stock-item-change-keep');
    await settleStock(tester);
    expect(_focusIn('stock-item-form-at-keep'), isTrue);
    expect(_focusSeen(tester), isTrue);
    final point = find.descendant(of: usesKey('stock-item-form-at-keep'), matching: usesKey('stock-item-form-reorder-point-s-1'));
    expect(tester.widget<EditableText>(find.descendant(of: point, matching: find.byType(EditableText))).controller.text, '4');
    expect(tester.getRect(point).bottom, lessThanOrEqualTo(844), reason: 'the field is seen without scrolling');
    expect(tester.getRect(point).top, greaterThanOrEqualTo(0));
  });

  testWidgets('who may not change the item sees the uses without Change', (tester) async {
    await _page(tester, _PageShop()..held = _packed, held: const {WorkspacePermission.viewStock});
    expect(_said(tester, 'packs'), contains('4006381333931'));
    expect(find.text(usesEn.stockItemUseChange), findsNothing);
  });

  testWidgets('settings that could not be read say so and are read again', (tester) async {
    final shop = _PageShop()
      ..held = _packed
      ..readable = false;
    await _page(tester, shop);
    expect(usesKey('stock-item-section-use-packs'), findsNothing);
    expect(usesKey('stock-item-uses-failed'), findsOneWidget);
    shop.readable = true;
    await usesTap(tester, 'stock-item-uses-retry');
    await settleStock(tester);
    expect(_said(tester, 'packs'), contains('4006381333931'));
  });
}
