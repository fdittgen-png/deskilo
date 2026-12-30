// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods with its uses and its group, opened over a server of one item: for the tests of the uses and of the group.
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/application/stock_reads.dart';
import 'package:deskilo/features/stock/data/stock_refusals.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/stock_item_example.dart' show ItemExampleAsk;
import 'package:deskilo/features/stock/presentation/stock_item_form.dart';
import 'package:deskilo/features/stock/presentation/stock_item_group_draft.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'one_item_server.dart';

/// The English words the tests compare with.
final usesEn = AppLocalizationsEn();

/// The server with one dimension, sizes, which refuses what a test names.
class UsesShop extends OneItemServer {
  /// The groups of the business; empty where none are used, null while they cannot be read.
  List<ItemGroup>? drinks = const [];

  /// The settings the stored item keeps as its own in the group Drinks.
  Map<String, EffectiveParam>? effectiveOf;

  /// Why the server refuses to put the item into a group: its own answer, or what broke; null while it does not.
  Exception? refusesGroup;

  @override
  Future<List<ItemGroup>> groups(String workspaceId) async => drinks ?? (throw StateError('not read'));

  @override
  Future<ItemEffective> effective(String workspaceId, String itemId) async =>
      ItemEffective(itemId: itemId, groupId: this.group, params: effectiveOf ?? const {}, problems: const []);

  @override
  Future<GroupAssigned> assign(String workspaceId, {required String requestId, required String itemId, required int expectedRevision, required String? groupId, bool apply = true}) async {
    if (refusesGroup case final PostgrestException refusal) throwStockFailure(refusal, StackTrace.current);
    if (refusesGroup case final broken?) throw broken;
    return super.assign(workspaceId, requestId: requestId, itemId: itemId, expectedRevision: expectedRevision, groupId: groupId, apply: apply);
  }

  /// What suppliers sell the stored item for.
  List<SupplierItemMapping> articles = const [];

  /// How often these were read.
  int articlesRead = 0;

  @override
  Future<List<SupplierItemMapping>> mappings(String workspaceId) async {
    articlesRead++;
    return articles;
  }

  /// The refusal of the next variants, once.
  StockConfigRefused? refusesVariants;

  @override
  Future<List<StockDimension>> dimensions(String workspaceId) async => const [
    StockDimension(id: 'd-size', revision: 1, name: 'Size', active: true, values: [
      StockDimensionValue(id: 's', label: 'S', active: true),
      StockDimensionValue(id: 'm', label: 'M', active: true),
    ]),
  ];

  @override
  Future<StockSaved> saveVariants(String workspaceId, String itemId, {required List<StockVariant> variants, required int expectedRevision, required String requestId}) async {
    if (refusesVariants case final refusal?) {
      refusesVariants = null;
      throw refusal;
    }
    return super.saveVariants(workspaceId, itemId, variants: variants, expectedRevision: expectedRevision, requestId: requestId);
  }

  @override
  int beforeVat(int grossCents, double percent) => grossCents;
}

/// What has the key [key].
Finder usesKey(String key) => find.byKey(ValueKey(key));

/// The box, a pack this business has among its units.
const _box = WorkspaceUnit(code: 'box', dimension: UnitDimension.package, factorNum: 1, factorDen: 1);

/// A box of six.
const usesPack = StockUnitDraft(unit: 'box', factorNum: 6, factorDen: 1);
/// The size S of the stored item.
const usesSmall = StockVariant(id: 'v-s', values: {'d-size': 's'}, priceCents: null, active: true, label: 'Size: S', codes: [StockCodeDraft(code: '111', kind: 'own')]);

/// The stored item with a pack, a size and a code on that size.
StockItemConfig usesStored({int revision = 1, List<StockUnitDraft> units = const [usesPack], DateTime? movedSince, OwnUnit? ownPurchase}) => StockItemConfig(
  itemId: 'i-1', revision: revision, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'piece', tracking: 'none',
  shelfLifeDays: null, units: units, codes: const [StockCodeDraft(code: '111', kind: 'own', variantId: 'v-s')], movedSince: movedSince, ownPurchase: ownPurchase,
);

/// The stored item made of [amount] pieces of thread.
ItemComposition usesMadeOf(String amount, {int revision = 1}) => ItemComposition(
  variantId: null, revision: revision,
  parts: [CompositionPart(itemId: 'i-2', itemName: 'Thread', quantity: ExactQuantity.parse(amount), unit: 'piece', wastePercent: ExactQuantity.zero)],
);

/// The group Drinks, which says [params], under the group Goods.
List<ItemGroup> usesDrinks([Map<String, Object?> params = const {'tracking': 'lot'}, int revision = 1]) => [
  const ItemGroup(id: 'g-goods', parentId: null, name: 'Goods', revision: 1, params: {'inventory_unit': 'kg', 'tracking': 'none'}, items: 0),
  ItemGroup(id: 'g-drinks', parentId: 'g-goods', name: 'Drinks', revision: revision, params: params, items: 0),
];

/// What the line under the field of [parameter] says; null where there is none.
String? usesSource(WidgetTester tester, String parameter) {
  final line = usesKey('stock-item-source-$parameter');
  return line.evaluate().isEmpty ? null : tester.widget<Text>(line).data;
}

/// Whether the switch for batches and dates is on.
bool usesFollowed(WidgetTester tester) => tester.widget<SwitchListTile>(usesKey('stock-item-use-lots')).value;

/// A group that says something of every parameter there is.
final usesEveryParam = <String, Object?>{
  for (final p in ItemGroupParam.values)
    if (p != ItemGroupParam.unknown) p.wire: _paramValues[p.wire] ?? 7,
  groupParamSaleUnit: 'box',
};

/// What the group says where 7 is no value of the parameter.
const _paramValues = <String, Object?>{
  'tracking': 'expiry', 'shelf_life_days': 180, 'inventory_unit': 'kg', 'home_zone_id': 'p-1', 'sold_by_weight': true, 'till_shows_stock': true,
  'tag_mode': 'per_batch', 'supply_class': 'general', 'price_rounding': '0.05', 'vat_rate_id': 'r-1', 'default_purchase_vat_rate_id': 'r-1', 'label_template': 'tag_58',
};

/// Opens the form in [locale]: for a new item, or for [stored]. With [rates] the business charges VAT, unless [chargesVat] says it does not; [homes] are its places.
Future<void> usesOpen(WidgetTester tester, UsesShop shop, {ItemExampleAsk? example, bool tillOn = false, Size size = const Size(390, 844), double text = 1, StockItemConfig? stored, bool lots = true, bool recipes = true, bool variantsFail = false, bool mayPrices = true, OneItemCompositions? made, List<StockVatChoice>? rates, bool? chargesVat, StockReorder? reorder, String? lastRate, List<StockPlaceConfig> homes = const [], String? home, List<StockVariant> sizes = const [usesSmall], Locale? locale}) async {
  final vat = StockFormRead<StockVatChoice>(() async => rates ?? const []);
  final places = StockFormRead<StockPlaceConfig>(() async => homes);
  await Future.wait([vat.read(), places.read()]);
  final compositionsOf = made ?? OneItemCompositions();
  if (stored != null) {
    shop
      ..group = shop.drinks?.isEmpty ?? true ? null : 'g-drinks'
      ..held = stored
      ..kept = sizes;
  }
  final values = stored == null
      ? null
      : StockItemValues(name: 'Shirt', priceCents: 1500, vatRateId: '', unit: 'piece', home: home, purchaseUnit: stored.ownPurchase?.unit ?? '', more: StockItemMore.of(stored, reorder: {for (final p in await reorder?.points('ws-1') ?? const <StockReorderPoint>[]) p.siteId: reorderValuesOf({p.siteId: p})[p.siteId]!}, groupId: shop.drinks?.isEmpty ?? true ? null : 'g-drinks', variants: variantsFail ? const [] : shop.kept, components: componentDrafts(made?.kept)));
  var fails = variantsFail;
  final variants = StockFormRead<StockVariant>(() async => fails ? throw StateError('not read') : shop.kept);
  final compositions = StockFormRead<ItemComposition>(() => compositionsOf.compositions('ws-1', 'i-1'));
  await Future.wait([variants.read(), compositions.read()]);
  final settings = stored == null ? null : StockFormRead(() async => [await shop.effective('ws-1', 'i-1')]);
  final costs = stored == null || !mayPrices ? null : StockFormRead(() => shop.mappings('ws-1'));
  final group = shop.drinks?.isEmpty ?? false
      ? null
      : StockItemGroupSetup(move: stored == null ? null : (to) => StockReads(shop, groups: shop).groupMove('ws-1', 'i-1', to), groups: StockFormRead(() => shop.groups('ws-1')), effective: settings, mayPrices: mayPrices);
  await Future.wait([if (group != null) group.read() else ?settings?.read(), ?costs?.read()]);
  final points = reorder == null ? null : StockFormRead<StockReorderPoint>(() => reorder.points('ws-1'));
  await points?.read();
  final ordered = reorder == null ? null : StockItemReorderSave(reorder, points: reorderPointsOf(points!.value ?? const [], stored == null ? '' : 'i-1'));
  fails = false;
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          key: const ValueKey('open'),
          onPressed: () => StockItemForm.show(
            context,
            StockItemSave(reorder: ordered, services: shop, commands: shop, registry: shop, groups: shop, workspaceId: 'ws-1', compositions: compositionsOf, compositionRevision: made?.kept?.revision ?? 0, itemId: stored == null ? null : 'i-1', stored: values, config: stored),
            StockItemFormSetup(
              vat: vat, places: places, separator: '-', currency: 'EUR', unit: 'piece', example: example, tillOn: tillOn, chargesVat: chargesVat ?? rates != null, lastRate: lastRate,
              units: pickableUnits(const [...builtInUnits, _box], unitsOn: false),
              uses: StockItemUsesSetup(
                container: ProviderScope.containerOf(context, listen: false), commands: shop, workspaceId: 'ws-1', lots: lots, components: recipes,
                dimensions: StockFormRead(() => shop.dimensions('ws-1')), items: StockFormRead(() async => const []),
                variants: stored == null ? null : variants, compositions: stored == null ? null : compositions, group: group, reorder: points, settings: settings, costs: costs,
              ),
            ),
            start: values == null ? null : (values: values, config: stored),
          ),
          child: const Text('open'),
        ),
      ),
    ),
    size: size,
    textScale: text,
    locale: locale,
  );
  await tester.tap(usesKey('open'));
  await settleStock(tester);
}

/// Taps what [key] names, brought into view first.
Future<void> usesTap(WidgetTester tester, String key) async {
  await tester.ensureVisible(usesKey(key));
  await tester.tap(usesKey(key));
  await settleStock(tester);
}

/// Chooses [label] in the list [key].
Future<void> usesChoose(WidgetTester tester, String key, String label) async {
  await usesTap(tester, key);
  await tester.tap(find.text(label).last);
  await settleStock(tester);
}

/// Types the name and the price of a new shirt with one size.
Future<void> usesShirt(WidgetTester tester) async {
  await tester.enterText(usesKey('stock-new-item-name'), 'Shirt');
  await tester.enterText(usesKey('stock-new-item-price'), '15');
  await usesTap(tester, 'stock-item-use-variants');
  await usesTap(tester, 'stock-variants-value-m');
}
