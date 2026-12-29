// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods asks what is done with an item: a use opens its fields in the same form, one Save sends them, and a
// refusal, somebody else's change and a use switched off are each said where they belong.
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/stock_item_form.dart';
import 'package:deskilo/features/stock/presentation/stock_quantity_field.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'one_item_server.dart';

final _en = AppLocalizationsEn();

/// The server with one dimension, sizes, which refuses what a test names.
class _Shop extends OneItemServer {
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

/// Opens the form: for a new item, or for [stored].
Future<void> _open(WidgetTester tester, _Shop shop, {Size size = const Size(390, 844), double text = 1, StockItemConfig? stored, bool lots = true, bool recipes = true, bool variantsFail = false, OneItemCompositions? made}) async {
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
      : StockItemValues(name: 'Shirt', priceCents: 1500, vatRateId: '', unit: 'piece', more: StockItemMore.of(stored, variants: variantsFail ? const [] : shop.kept, components: componentDrafts(made?.kept)));
  var fails = variantsFail;
  final variants = StockFormRead<StockVariant>(() async => fails ? throw StateError('not read') : shop.kept);
  final compositions = StockFormRead<ItemComposition>(() => compositionsOf.compositions('ws-1', 'i-1'));
  await Future.wait([variants.read(), compositions.read()]);
  fails = false;
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          key: const ValueKey('open'),
          onPressed: () => StockItemForm.show(
            context,
            StockItemSave(services: shop, commands: shop, registry: shop, workspaceId: 'ws-1', compositions: compositionsOf, compositionRevision: made?.kept?.revision ?? 0, itemId: stored == null ? null : 'i-1', stored: values, config: stored),
            StockItemFormSetup(
              vat: vat, places: places, separator: '-', currency: 'EUR', unit: 'piece', chargesVat: false,
              units: [...pickableUnits(builtInUnits, unitsOn: false)],
              uses: StockItemUsesSetup(
                container: ProviderScope.containerOf(context, listen: false), commands: shop, workspaceId: 'ws-1', lots: lots, components: recipes,
                dimensions: StockFormRead(() => shop.dimensions('ws-1')), items: StockFormRead(() async => const []),
                variants: stored == null ? null : variants, compositions: stored == null ? null : compositions,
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
      await _open(tester, _Shop(), size: Size(width, 900), text: text);
      for (final use in ['lots', 'packs', 'variants', 'components']) {
        await _tap(tester, 'stock-item-use-$use');
      }
      final beside = tester.getRect(_key('stock-item-tracking')).left >= tester.getRect(_key('stock-item-use-lots')).right;
      expect(beside, width >= 768);
      expect(tester.takeException(), isNull);
    });
  }
}
