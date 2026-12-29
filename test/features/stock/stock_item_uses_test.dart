// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods asks what is done with an item: a use opens its fields in the same form, one Save sends them, and a
// refusal, somebody else's change and a use switched off are each said where they belong.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/item_group_text.dart';
import 'package:deskilo/features/stock/presentation/stock_item_form.dart';
import 'package:deskilo/features/stock/presentation/stock_item_group_draft.dart';
import 'package:deskilo/features/stock/presentation/stock_quantity_field.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'one_item_server.dart';

final _en = AppLocalizationsEn();

/// The server with one dimension, sizes, which refuses what a test names.
class _Shop extends OneItemServer {
  /// The groups of the business; empty where none are used, null while they cannot be read.
  List<ItemGroup>? drinks = const [];

  /// The settings the stored item keeps as its own in the group Drinks.
  Map<String, EffectiveParam>? effectiveOf;

  /// Whether the server refuses the group because it changes a price.
  bool refusesGroup = false;

  @override
  Future<List<ItemGroup>> groups(String workspaceId) async => drinks ?? (throw StateError('not read'));

  @override
  Future<ItemEffective> effective(String workspaceId, String itemId) async =>
      ItemEffective(itemId: itemId, groupId: 'g-drinks', params: effectiveOf ?? const {}, problems: const []);

  @override
  Future<GroupAssigned> assign(String workspaceId, {required String requestId, required String itemId, required int expectedRevision, required String? groupId, bool apply = true}) async {
    if (refusesGroup) throw const PostgrestException(message: 'not allowed to change what an item costs or sells for', code: DkCode.dkn01);
    return super.assign(workspaceId, requestId: requestId, itemId: itemId, expectedRevision: expectedRevision, groupId: groupId, apply: apply);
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

Finder _key(String key) => find.byKey(ValueKey(key));

const _pack = StockUnitDraft(unit: 'box', factorNum: 6, factorDen: 1);
const _small = StockVariant(id: 'v-s', values: {'d-size': 's'}, priceCents: null, active: true, label: 'Size: S');

/// The stored item with a pack, a size and a code on that size.
StockItemConfig _stored({int revision = 1, List<StockUnitDraft> units = const [_pack], DateTime? movedSince}) => StockItemConfig(
  itemId: 'i-1', revision: revision, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'piece', tracking: 'none',
  shelfLifeDays: null, units: units, codes: const [StockCodeDraft(code: '111', kind: 'own', variantId: 'v-s')], movedSince: movedSince,
);

/// The stored item made of [amount] pieces of thread.
ItemComposition _madeOf(String amount, {int revision = 1}) => ItemComposition(
  variantId: null, revision: revision,
  parts: [CompositionPart(itemId: 'i-2', itemName: 'Thread', quantity: ExactQuantity.parse(amount), unit: 'piece', wastePercent: ExactQuantity.zero)],
);

/// The group Drinks, which says [params], under the group Goods.
List<ItemGroup> _drinks([Map<String, Object?> params = const {'tracking': 'lot'}, int revision = 1]) => [
  const ItemGroup(id: 'g-goods', parentId: null, name: 'Goods', revision: 1, params: {'inventory_unit': 'kg', 'tracking': 'none'}, items: 0),
  ItemGroup(id: 'g-drinks', parentId: 'g-goods', name: 'Drinks', revision: revision, params: params, items: 0),
];

/// What the line under the field of [parameter] says; null where there is none.
String? _source(WidgetTester tester, String parameter) {
  final line = _key('stock-item-source-$parameter');
  return line.evaluate().isEmpty ? null : tester.widget<Text>(line).data;
}

/// Whether the switch for batches and dates is on.
bool _followed(WidgetTester tester) => tester.widget<SwitchListTile>(_key('stock-item-use-lots')).value;

/// Opens the form: for a new item, or for [stored].
Future<void> _open(WidgetTester tester, _Shop shop, {Size size = const Size(390, 844), double text = 1, StockItemConfig? stored, bool lots = true, bool recipes = true, bool variantsFail = false, bool mayPrices = true, OneItemCompositions? made}) async {
  final vat = StockFormRead<StockVatChoice>(() async => const []);
  final places = StockFormRead<StockPlaceConfig>(() async => const []);
  await Future.wait([vat.read(), places.read()]);
  final compositionsOf = made ?? OneItemCompositions();
  if (stored != null) {
    shop
      ..held = stored
      ..kept = const [_small];
  }
  final values = stored == null
      ? null
      : StockItemValues(name: 'Shirt', priceCents: 1500, vatRateId: '', unit: 'piece', more: StockItemMore.of(stored, groupId: shop.drinks?.isEmpty ?? true ? null : 'g-drinks', variants: variantsFail ? const [] : shop.kept, components: componentDrafts(made?.kept)));
  var fails = variantsFail;
  final variants = StockFormRead<StockVariant>(() async => fails ? throw StateError('not read') : shop.kept);
  final compositions = StockFormRead<ItemComposition>(() => compositionsOf.compositions('ws-1', 'i-1'));
  await Future.wait([variants.read(), compositions.read()]);
  final group = shop.drinks?.isEmpty ?? false
      ? null
      : StockItemGroupSetup(groups: StockFormRead(() => shop.groups('ws-1')), effective: stored == null ? null : StockFormRead(() async => [await shop.effective('ws-1', 'i-1')]), mayPrices: mayPrices);
  await group?.read();
  fails = false;
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          key: const ValueKey('open'),
          onPressed: () => StockItemForm.show(
            context,
            StockItemSave(services: shop, commands: shop, registry: shop, groups: shop, workspaceId: 'ws-1', compositions: compositionsOf, compositionRevision: made?.kept?.revision ?? 0, itemId: stored == null ? null : 'i-1', stored: values, config: stored),
            StockItemFormSetup(
              vat: vat, places: places, separator: '-', currency: 'EUR', unit: 'piece', chargesVat: false,
              units: [...pickableUnits(builtInUnits, unitsOn: false)],
              uses: StockItemUsesSetup(
                container: ProviderScope.containerOf(context, listen: false), commands: shop, workspaceId: 'ws-1', lots: lots, components: recipes,
                dimensions: StockFormRead(() => shop.dimensions('ws-1')), items: StockFormRead(() async => const []),
                variants: stored == null ? null : variants, compositions: stored == null ? null : compositions, group: group,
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
  );
  await tester.tap(_key('open'));
  await settleStock(tester);
}

/// Taps what [key] names, brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await settleStock(tester);
}

/// Chooses [label] in the list [key].
Future<void> _choose(WidgetTester tester, String key, String label) async {
  await _tap(tester, key);
  await tester.tap(find.text(label).last);
  await settleStock(tester);
}

/// Types the name and the price of a new shirt with one size.
Future<void> _shirt(WidgetTester tester) async {
  await tester.enterText(_key('stock-new-item-name'), 'Shirt');
  await tester.enterText(_key('stock-new-item-price'), '15');
  await _tap(tester, 'stock-item-use-variants');
  await _choose(tester, 'stock-variant-0-d-size', 'M');
}

void main() {
  testWidgets('a group that tracks batches turns that use on and says where it comes from', (tester) async {
    final shop = _Shop()..drinks = _drinks();
    await _open(tester, shop);
    await tester.enterText(_key('stock-new-item-name'), 'Cola');
    await tester.enterText(_key('stock-new-item-price'), '2');
    expect(_followed(tester), isFalse);
    await _choose(tester, 'stock-item-form-group', 'Drinks');
    expect(_followed(tester), isTrue);
    expect(_source(tester, 'tracking'), _en.itemGroupFrom('Drinks'));
    // the group above says what Drinks leaves open
    expect(_source(tester, 'inventory_unit'), _en.itemGroupFrom('Goods'));
    await _tap(tester, 'stock-new-item-save');
    expect(shop.held!.tracking, 'lot');
    expect(shop.log.where((l) => l.startsWith('settings')), ['settings sellable=true'], reason: 'what the group wrote is not sent as the own value of the item');
    expect(shop.log.last, 'settings sellable=true');
  });

  testWidgets('a changed value is the own one, and goes back to the group', (tester) async {
    final shop = _Shop()..drinks = _drinks();
    await _open(tester, shop);
    await _choose(tester, 'stock-item-form-group', 'Drinks');
    await _tap(tester, 'stock-item-use-lots');
    expect(_source(tester, 'tracking'), _en.itemGroupOwn);
    await _tap(tester, 'stock-item-use-group-tracking');
    expect(_followed(tester), isTrue);
    expect(_source(tester, 'tracking'), _en.itemGroupFrom('Drinks'));
    await _tap(tester, 'stock-item-use-lots');
    await _choose(tester, 'stock-item-form-group', _en.itemGroupAssignNone);
    await _choose(tester, 'stock-item-form-group', 'Drinks');
    expect(_source(tester, 'tracking'), _en.itemGroupOwn, reason: 'what the person chose stays');
  });

  testWidgets('a stored value of its own is given back by a command that says so', (tester) async {
    final shop = _Shop()
      ..drinks = _drinks()
      ..effectiveOf = const {'tracking': EffectiveParam(value: 'none', source: 'item')};
    await _open(tester, shop, stored: _stored());
    expect(_source(tester, 'tracking'), _en.itemGroupOwn);
    await _tap(tester, 'stock-item-use-group-tracking');
    shop.loses = 'inherit tracking';
    await _tap(tester, 'stock-new-item-save');
    expect(_key('stock-new-item-save'), findsOneWidget, reason: 'the answer got lost: the form stays');
    await _tap(tester, 'stock-new-item-save');
    expect(shop.log, ['inherit tracking', 'inherit tracking again']);
    expect(shop.held!.tracking, 'lot');
  });

  testWidgets('every value a group can set reaches the form, or is named as set in the group only', (tester) async {
    const values = {
      'tracking': 'expiry', 'shelf_life_days': 180, 'inventory_unit': 'kg', 'home_zone_id': 'p-1', 'sold_by_weight': true, 'till_shows_stock': true,
      'tag_mode': 'per_batch', 'supply_class': 'general', 'price_rounding': '0.05', 'vat_rate_id': 'r-1', 'default_purchase_vat_rate_id': 'r-1', 'label_template': 'tag_58',
    };
    final shop = _Shop()..drinks = _drinks({for (final p in ItemGroupParam.values) if (p != ItemGroupParam.unknown) p.wire: values[p.wire] ?? 7, groupParamSaleUnit: 'box'});
    await _open(tester, shop);
    await _choose(tester, 'stock-item-form-group', 'Drinks');
    await _tap(tester, 'stock-item-form-more');
    final only = tester.widget<Text>(_key('stock-item-form-group-only')).data!;
    // the business charges no VAT and has no places here: these two fields are not shown, so nothing stands under them
    final unseen = {ItemGroupParam.saleVat, ItemGroupParam.homeZone};
    for (final p in ItemGroupParam.values.where((p) => p != ItemGroupParam.unknown && !unseen.contains(p))) {
      final named = only.contains(itemGroupParamLabel(_en, p.wire));
      expect(_source(tester, p.wire) == _en.itemGroupFrom('Drinks'), !named, reason: '${p.wire} stands at its field or is named, one of the two');
    }
    expect(_source(tester, groupParamSaleUnit), _en.itemGroupFrom('Drinks'));
  });

  testWidgets('a group changed meanwhile: nothing is saved, it is told, the typed name stays and the values are read again', (tester) async {
    final shop = _Shop()..drinks = _drinks();
    await _open(tester, shop);
    await tester.enterText(_key('stock-new-item-name'), 'Cola');
    await tester.enterText(_key('stock-new-item-price'), '2');
    await _choose(tester, 'stock-item-form-group', 'Drinks');
    shop.drinks = _drinks(const {'tracking': 'expiry', 'shelf_life_days': 90}, 2);
    await _tap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty);
    expect(find.text(_en.stockItemGroupMoved('Drinks')), findsOneWidget);
    expect(find.text('Cola'), findsOneWidget);
    expect(find.text('90'), findsOneWidget);
    shop.drinks = [_drinks().first];
    await _tap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty);
    expect(_followed(tester), isFalse, reason: 'the group is gone, and with it what it gave');
    await _tap(tester, 'stock-new-item-save');
    expect(shop.made, 1);
  });

  testWidgets('a group that changes the price is refused at its field, with who can choose it', (tester) async {
    final shop = _Shop()
      ..drinks = _drinks()
      ..refusesGroup = true;
    await _open(tester, shop, mayPrices: false);
    await tester.enterText(_key('stock-new-item-name'), 'Cola');
    await tester.enterText(_key('stock-new-item-price'), '2');
    await _choose(tester, 'stock-item-form-group', 'Drinks');
    await _tap(tester, 'stock-new-item-save');
    expect(tester.widget<Text>(_key('stock-item-form-group-refused')).data, contains(_en.stockItemGroupFinances(_en.permManageServices, _en.permViewFinances)));
    expect(shop.held!.sellable, isFalse);
  });

  testWidgets('groups that could not be read are unknown, and are read again', (tester) async {
    final shop = _Shop()..drinks = null;
    await _open(tester, shop);
    expect(_key('stock-item-form-group-failed'), findsOneWidget);
    expect(_key('stock-item-form-group'), findsNothing);
    shop.drinks = _drinks();
    await tester.tap(find.descendant(of: _key('stock-item-form-group-failed'), matching: find.byType(TextButton)));
    await settleStock(tester);
    await _choose(tester, 'stock-item-form-group', 'Drinks');
    expect(_source(tester, 'tracking'), _en.itemGroupFrom('Drinks'));
  });

  testWidgets('a use that is switched on opens its fields in the same form, and one Save sends them', (tester) async {
    final shop = _Shop();
    await _open(tester, shop);
    expect(find.text(_en.stockItemUsesTitle), findsOneWidget);
    expect(_key('stock-variant-0-d-size'), findsNothing);
    await _shirt(tester);
    await _tap(tester, 'stock-item-use-lots');
    expect(_key('stock-item-tracking'), findsOneWidget);
    await _tap(tester, 'stock-new-item-save');
    expect(shop.log, ['create sellable=false 1500', 'service 1500', 'variants', 'settings sellable=false', 'settings sellable=true']);
    expect(shop.kept.single.values, {'d-size': 'm'});
    expect(shop.held!.tracking, 'lot');
    expect(_key('stock-new-item-save'), findsNothing);
  });

  testWidgets('a simple item stays one command, whatever uses the form offers', (tester) async {
    final shop = _Shop();
    await _open(tester, shop);
    await tester.enterText(_key('stock-new-item-name'), 'Beer');
    await tester.enterText(_key('stock-new-item-price'), '5');
    await _tap(tester, 'stock-new-item-save');
    expect(shop.log, ['create sellable=true 500']);
  });

  testWidgets('a use whose function is off is not there', (tester) async {
    await _open(tester, _Shop(), lots: false, recipes: false);
    expect(_key('stock-item-use-lots'), findsNothing);
    expect(_key('stock-item-use-components'), findsNothing);
    for (final use in ['keep', 'packs', 'variants']) {
      expect(_key('stock-item-use-$use'), findsOneWidget);
    }
  });

  testWidgets('a refused part is named, with what is saved and that it is not on sale; Save goes on from there', (tester) async {
    final shop = _Shop()..refusesVariants = const StockConfigRefused('variants[0].values', StockRefusal.variantCombinationDuplicate);
    await _open(tester, shop);
    await _shirt(tester);
    await _tap(tester, 'stock-new-item-save');
    expect(find.textContaining(_en.stockItemPartItem), findsWidgets);
    expect(find.textContaining(_en.stockItemPartVariants), findsWidgets);
    expect(find.textContaining(_en.stockItemNotOnSaleYet), findsOneWidget);
    expect(shop.held!.sellable, isFalse);
    await _tap(tester, 'stock-new-item-save');
    expect(shop.made, 1);
    expect(shop.held!.sellable, isTrue);
  });

  testWidgets('closing a half-saved new item says that it stays, and where', (tester) async {
    final shop = _Shop()..refusesVariants = const StockConfigRefused('variants[0].values', StockRefusal.variantCombinationDuplicate);
    await _open(tester, shop);
    await _shirt(tester);
    await _tap(tester, 'stock-new-item-save');
    await tester.binding.handlePopRoute();
    await settleStock(tester);
    // the form asks first whether what was typed may go
    if (_key('unsaved-changes-discard').evaluate().isNotEmpty) {
      await tester.tap(_key('unsaved-changes-discard'));
      await settleStock(tester);
    }
    expect(find.text(_en.stockItemKeptUnfinished('Shirt')), findsOneWidget);
  });

  testWidgets('a stored item shows its uses; packs switched off say what happens, and the code of a size stays on it', (tester) async {
    final shop = _Shop();
    await _open(tester, shop, stored: _stored());
    expect(_key('stock-unit-0-num'), findsOneWidget);
    expect(_key('stock-variant-0-d-size'), findsOneWidget);
    await _tap(tester, 'stock-item-use-packs');
    expect(find.text(_en.stockItemUseOffPacks), findsOneWidget);
    expect(shop.log, isEmpty);
    await _tap(tester, 'stock-new-item-save');
    expect(shop.log, ['settings sellable=true']);
    expect(shop.held!.units, isEmpty);
    expect(shop.held!.codes.single.variantId, 'v-s');
  });

  testWidgets('sizes with stock are refused beside their switch', (tester) async {
    final shop = _Shop()..refusesVariants = const StockConfigRefused('variants', StockRefusal.variantHasStock);
    await _open(tester, shop, stored: _stored());
    await _tap(tester, 'stock-item-use-variants');
    expect(find.text(_en.stockItemUseOffVariants), findsOneWidget);
    await _tap(tester, 'stock-new-item-save');
    expect(_key('stock-item-use-variants-refused'), findsOneWidget);
    expect(shop.kept, hasLength(1));
  });

  testWidgets('somebody else changed the packs: they are told, and the typed size stays', (tester) async {
    final shop = _Shop();
    await _open(tester, shop, stored: _stored());
    await tester.enterText(_key('stock-variant-0-price'), '12');
    shop.held = _stored(revision: 2, units: const [StockUnitDraft(unit: 'box', factorNum: 12, factorDen: 1)]);
    await _tap(tester, 'stock-new-item-save');
    expect(find.textContaining('box (12)'), findsOneWidget);
    expect(tester.widget<EditableText>(find.descendant(of: _key('stock-unit-0-num'), matching: find.byType(EditableText))).controller.text, '12');
    await _tap(tester, 'stock-new-item-save');
    expect(shop.kept.single.priceCents, 1200);
    expect(shop.held!.units.single.factorNum, 12);
  });

  testWidgets('somebody else added a size: it is told, the typed pack stays and the size is not written over', (tester) async {
    final shop = _Shop();
    await _open(tester, shop, stored: _stored());
    await tester.enterText(_key('stock-unit-0-num'), '8');
    shop
      ..kept = const [_small, StockVariant(id: 'v-m', values: {'d-size': 'm'}, priceCents: null, active: true, label: 'Size: M')]
      ..held = _stored(revision: 2);
    await _tap(tester, 'stock-new-item-save');
    expect(find.textContaining('Size: M'), findsWidgets);
    await _tap(tester, 'stock-new-item-save');
    expect(shop.held!.units.single.factorNum, 8);
    expect(shop.kept, hasLength(2));
  });

  /// The field of how much of the first component goes in.
  final amount = find.descendant(of: find.byWidgetPredicate((w) => w is StockQuantityField && w.fieldKey == 'parts[0].quantity'), matching: find.byType(EditableText));

  /// What is typed there.
  String typed(WidgetTester tester) => tester.widget<EditableText>(amount).controller.text;

  testWidgets('somebody else changed the components: untouched they take the new amount, and the typed pack stays', (tester) async {
    final shop = _Shop();
    final made = OneItemCompositions()..kept = _madeOf('2');
    await _open(tester, shop, stored: _stored(), made: made);
    expect(typed(tester), '2');
    await tester.enterText(_key('stock-unit-0-num'), '8');
    shop.held = _stored(revision: 2);
    made.kept = _madeOf('5', revision: 2);
    await _tap(tester, 'stock-new-item-save');
    expect(find.textContaining(_en.stockItemUseComponents), findsWidgets);
    expect(typed(tester), '5');
    await _tap(tester, 'stock-new-item-save');
    expect(shop.held!.units.single.factorNum, 8);
    expect(made.asked, isEmpty);
  });

  testWidgets('somebody else changed the components the person is typing: it is told, and what was typed stays', (tester) async {
    final shop = _Shop();
    final made = OneItemCompositions()..kept = _madeOf('2');
    await _open(tester, shop, stored: _stored(), made: made);
    await tester.enterText(amount, '3');
    made.kept = _madeOf('5', revision: 2);
    await _tap(tester, 'stock-new-item-save');
    expect(made.asked, isEmpty);
    expect(typed(tester), '3');
    await _tap(tester, 'stock-new-item-save');
    expect(made.asked, [(2, 1)]);
  });

  testWidgets('sizes that could not be read are unknown, not none, and are read again', (tester) async {
    final shop = _Shop();
    await _open(tester, shop, stored: _stored(), variantsFail: true);
    expect(_key('stock-variant-0-d-size'), findsNothing);
    await tester.ensureVisible(_key('stock-item-form-variants-failed'));
    await tester.tap(find.descendant(of: _key('stock-item-form-variants-failed'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    await settleStock(tester);
    expect(_key('stock-variant-0-d-size'), findsOneWidget);
    await _tap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty);
  });

  for (final (width, text) in const [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
    testWidgets('${width.round()} wide, text at ${(text * 100).round()} %: every use opens', (tester) async {
      await _open(tester, _Shop()..drinks = _drinks(), size: Size(width, 900), text: text);
      await _choose(tester, 'stock-item-form-group', 'Goods');
      for (final use in ['lots', 'packs', 'variants', 'components']) {
        await _tap(tester, 'stock-item-use-$use');
      }
      final beside = tester.getRect(_key('stock-item-tracking')).left >= tester.getRect(_key('stock-item-use-lots')).right;
      expect(beside, width >= 768);
      expect(tester.takeException(), isNull);
    });
  }
}
