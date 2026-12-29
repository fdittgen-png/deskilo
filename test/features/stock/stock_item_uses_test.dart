// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods asks what is done with an item: a use opens its fields in the same form, one Save sends them, and a
// refusal, somebody else's change and a use switched off are each said where they belong.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/item_group_text.dart';
import 'package:deskilo/features/stock/presentation/stock_quantity_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'one_item_server.dart';
import 'stock_item_uses_app.dart';

void main() {
  testWidgets('a group that tracks batches turns that use on and says where it comes from', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks();
    await usesOpen(tester, shop);
    await tester.enterText(usesKey('stock-new-item-name'), 'Cola');
    await tester.enterText(usesKey('stock-new-item-price'), '2');
    expect(usesFollowed(tester), isFalse);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    expect(usesFollowed(tester), isTrue);
    expect(usesSource(tester, 'tracking'), usesEn.itemGroupFrom('Drinks'));
    // the group above says what Drinks leaves open
    expect(usesSource(tester, 'inventory_unit'), usesEn.itemGroupFrom('Goods'));
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.held!.tracking, 'lot');
    expect(shop.log.where((l) => l.startsWith('settings')), ['settings sellable=true'], reason: 'what the group wrote is not sent as the own value of the item');
    expect(shop.log.last, 'settings sellable=true');
  });

  testWidgets('a changed value is the own one, and goes back to the group', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks();
    await usesOpen(tester, shop);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    await usesTap(tester, 'stock-item-use-lots');
    expect(usesSource(tester, 'tracking'), usesEn.itemGroupOwn);
    await usesTap(tester, 'stock-item-use-group-tracking');
    expect(usesFollowed(tester), isTrue);
    expect(usesSource(tester, 'tracking'), usesEn.itemGroupFrom('Drinks'));
    await usesTap(tester, 'stock-item-use-lots');
    await usesChoose(tester, 'stock-item-form-group', usesEn.itemGroupAssignNone);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    expect(usesSource(tester, 'tracking'), usesEn.itemGroupOwn, reason: 'what the person chose stays');
  });

  testWidgets('a stored value of its own is given back by a command that says so', (tester) async {
    final shop = UsesShop()
      ..drinks = usesDrinks()
      ..effectiveOf = const {'tracking': EffectiveParam(value: 'none', source: 'item')};
    await usesOpen(tester, shop, stored: usesStored());
    expect(usesSource(tester, 'tracking'), usesEn.itemGroupOwn);
    await usesTap(tester, 'stock-item-use-group-tracking');
    shop.loses = 'inherit tracking';
    await usesTap(tester, 'stock-new-item-save');
    expect(usesKey('stock-new-item-save'), findsOneWidget, reason: 'the answer got lost: the form stays');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, ['inherit tracking', 'inherit tracking again']);
    expect(shop.held!.tracking, 'lot');
  });

  testWidgets('every value a group can set reaches the form, or is named as set in the group only', (tester) async {
    const values = {
      'tracking': 'expiry', 'shelf_life_days': 180, 'inventory_unit': 'kg', 'home_zone_id': 'p-1', 'sold_by_weight': true, 'till_shows_stock': true,
      'tag_mode': 'per_batch', 'supply_class': 'general', 'price_rounding': '0.05', 'vat_rate_id': 'r-1', 'default_purchase_vat_rate_id': 'r-1', 'label_template': 'tag_58',
    };
    final shop = UsesShop()..drinks = usesDrinks({for (final p in ItemGroupParam.values) if (p != ItemGroupParam.unknown) p.wire: values[p.wire] ?? 7, groupParamSaleUnit: 'box'});
    await usesOpen(tester, shop);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    await usesTap(tester, 'stock-item-form-more');
    final only = tester.widget<Text>(usesKey('stock-item-form-group-only')).data!;
    // the business charges no VAT and has no places here: these two fields are not shown, so nothing stands under them
    final unseen = {ItemGroupParam.saleVat, ItemGroupParam.homeZone};
    for (final p in ItemGroupParam.values.where((p) => p != ItemGroupParam.unknown && !unseen.contains(p))) {
      final named = only.contains(itemGroupParamLabel(usesEn, p.wire));
      expect(usesSource(tester, p.wire) == usesEn.itemGroupFrom('Drinks'), !named, reason: '${p.wire} stands at its field or is named, one of the two');
    }
    expect(usesSource(tester, groupParamSaleUnit), usesEn.itemGroupFrom('Drinks'));
    // with a cost the margin and the rounding are in the proposed price, which says so: they are no longer the group's alone
    await tester.ensureVisible(usesKey('stock-item-cost'));
    await tester.enterText(usesKey('stock-item-cost'), '4');
    await settleStock(tester);
    expect(usesKey('stock-item-price-from'), findsOneWidget);
    final left = tester.widget<Text>(usesKey('stock-item-form-group-only')).data!;
    for (final p in [ItemGroupParam.targetMargin, ItemGroupParam.priceRounding]) {
      expect(left, isNot(contains(itemGroupParamLabel(usesEn, p.wire))));
    }
  });

  testWidgets('a group changed meanwhile: nothing is saved, it is told, the typed name stays and the values are read again', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks();
    await usesOpen(tester, shop);
    await tester.enterText(usesKey('stock-new-item-name'), 'Cola');
    await tester.enterText(usesKey('stock-new-item-price'), '2');
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    shop.drinks = usesDrinks(const {'tracking': 'expiry', 'shelf_life_days': 90}, 2);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty);
    expect(find.text(usesEn.stockItemGroupMoved('Drinks')), findsOneWidget);
    expect(find.text('Cola'), findsOneWidget);
    expect(find.text('90'), findsOneWidget);
    shop.drinks = [usesDrinks().first];
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty);
    expect(usesFollowed(tester), isFalse, reason: 'the group is gone, and with it what it gave');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.made, 1);
  });

  testWidgets('a group that changes the price is refused at its field, with who can choose it', (tester) async {
    final shop = UsesShop()
      ..drinks = usesDrinks()
      ..refusesGroup = const PostgrestException(message: 'not allowed to change what an item costs or sells for', code: DkCode.dkn01);
    await usesOpen(tester, shop, mayPrices: false);
    await tester.enterText(usesKey('stock-new-item-name'), 'Cola');
    await tester.enterText(usesKey('stock-new-item-price'), '2');
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    await usesTap(tester, 'stock-new-item-save');
    expect(tester.widget<Text>(usesKey('stock-item-form-group-refused')).data, contains(usesEn.stockItemGroupFinances(usesEn.permManageServices, usesEn.permViewFinances)));
    expect(shop.held!.sellable, isFalse);
  });

  testWidgets('groups that could not be read are unknown, and are read again', (tester) async {
    final shop = UsesShop()..drinks = null;
    await usesOpen(tester, shop);
    expect(usesKey('stock-item-form-group-failed'), findsOneWidget);
    expect(usesKey('stock-item-form-group'), findsNothing);
    shop.drinks = usesDrinks();
    await tester.tap(find.descendant(of: usesKey('stock-item-form-group-failed'), matching: find.byType(TextButton)));
    await settleStock(tester);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    expect(usesSource(tester, 'tracking'), usesEn.itemGroupFrom('Drinks'));
  });

  testWidgets('a use that is switched on opens its fields in the same form, and one Save sends them', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop);
    expect(find.text(usesEn.stockItemUsesTitle), findsOneWidget);
    expect(usesKey('stock-variant-0-d-size'), findsNothing);
    await usesShirt(tester);
    await usesTap(tester, 'stock-item-use-lots');
    expect(usesKey('stock-item-tracking'), findsOneWidget);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, ['create sellable=false 1500', 'service 1500', 'variants', 'settings sellable=false', 'settings sellable=true']);
    expect(shop.kept.single.values, {'d-size': 'm'});
    expect(shop.held!.tracking, 'lot');
    expect(usesKey('stock-new-item-save'), findsNothing);
  });

  testWidgets('a simple item stays one command, whatever uses the form offers', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop);
    await tester.enterText(usesKey('stock-new-item-name'), 'Beer');
    await tester.enterText(usesKey('stock-new-item-price'), '5');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, ['create sellable=true 500']);
  });

  testWidgets('a use whose function is off is not there', (tester) async {
    await usesOpen(tester, UsesShop(), lots: false, recipes: false);
    expect(usesKey('stock-item-use-lots'), findsNothing);
    expect(usesKey('stock-item-use-components'), findsNothing);
    for (final use in ['keep', 'packs', 'variants']) {
      expect(usesKey('stock-item-use-$use'), findsOneWidget);
    }
  });

  testWidgets('a refused part is named, with what is saved and that it is not on sale; Save goes on from there', (tester) async {
    final shop = UsesShop()..refusesVariants = const StockConfigRefused('variants[0].values', StockRefusal.variantCombinationDuplicate);
    await usesOpen(tester, shop);
    await usesShirt(tester);
    await usesTap(tester, 'stock-new-item-save');
    expect(find.textContaining(usesEn.stockItemPartItem), findsWidgets);
    expect(find.textContaining(usesEn.stockItemPartVariants), findsWidgets);
    expect(find.textContaining(usesEn.stockItemNotOnSaleYet), findsOneWidget);
    expect(shop.held!.sellable, isFalse);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.made, 1);
    expect(shop.held!.sellable, isTrue);
  });

  testWidgets('closing a half-saved new item says that it stays, and where', (tester) async {
    final shop = UsesShop()..refusesVariants = const StockConfigRefused('variants[0].values', StockRefusal.variantCombinationDuplicate);
    await usesOpen(tester, shop);
    await usesShirt(tester);
    await usesTap(tester, 'stock-new-item-save');
    await tester.binding.handlePopRoute();
    await settleStock(tester);
    // the form asks first whether what was typed may go
    if (usesKey('unsaved-changes-discard').evaluate().isNotEmpty) {
      await tester.tap(usesKey('unsaved-changes-discard'));
      await settleStock(tester);
    }
    expect(find.text(usesEn.stockItemKeptUnfinished('Shirt')), findsOneWidget);
  });

  testWidgets('a stored item shows its uses; packs switched off say what happens, and the code of a size stays on it', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop, stored: usesStored());
    expect(usesKey('stock-unit-0-num'), findsOneWidget);
    expect(usesKey('stock-variant-0-d-size'), findsOneWidget);
    await usesTap(tester, 'stock-item-use-packs');
    expect(find.text(usesEn.stockItemUseOffPacks), findsOneWidget);
    expect(shop.log, isEmpty);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, ['settings sellable=true']);
    expect(shop.held!.units, isEmpty);
    expect(shop.held!.codes.single.variantId, 'v-s');
  });

  testWidgets('the code of a size is changed among the sizes, refused at its field and saved on that size', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop, stored: usesStored());
    final code = find.descendant(of: usesKey('stock-item-form-at-variants'), matching: usesKey('stock-code-0-code'));
    expect(code, findsOneWidget);
    expect(find.descendant(of: usesKey('stock-item-form-at-variants'), matching: find.text(usesSmall.label)), findsOneWidget, reason: 'it says whose code it is');
    await usesTap(tester, 'stock-item-use-packs');
    await tester.enterText(code, '');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty, reason: 'a code without its number is not sent, whether the item has packs or not');
    await tester.enterText(code, '222');
    await usesTap(tester, 'stock-new-item-save');
    expect([for (final c in shop.held!.codes) (c.code, c.variantId)], [('222', 'v-s')]);
  });

  testWidgets('the code of a size is taken away', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop, stored: usesStored());
    await usesTap(tester, 'stock-code-0-remove');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.held!.codes, isEmpty);
    expect(shop.held!.units, hasLength(1));
  });

  testWidgets('the switch for the stock says whether the item is a product or a service', (tester) async {
    await usesOpen(tester, UsesShop(), stored: usesStored());
    String? kind() => tester.widget<Text>(usesKey('stock-item-kind')).data;
    expect(kind(), usesEn.itemKindProduct);
    await usesTap(tester, 'stock-item-use-keep');
    expect(kind(), usesEn.itemKindService);
    expect(find.text(usesEn.stockItemUseOffKeep), findsOneWidget);
  });

  testWidgets('sizes with stock are refused beside their switch', (tester) async {
    final shop = UsesShop()..refusesVariants = const StockConfigRefused('variants', StockRefusal.variantHasStock);
    await usesOpen(tester, shop, stored: usesStored());
    await usesTap(tester, 'stock-item-use-variants');
    expect(find.text(usesEn.stockItemUseOffVariants), findsOneWidget);
    await usesTap(tester, 'stock-new-item-save');
    expect(usesKey('stock-item-use-variants-refused'), findsOneWidget);
    expect(shop.kept, hasLength(1));
  });

  testWidgets('somebody else changed the packs: they are told, and the typed size stays', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop, stored: usesStored());
    await tester.enterText(usesKey('stock-variant-0-price'), '12');
    shop.held = usesStored(revision: 2, units: const [StockUnitDraft(unit: 'box', factorNum: 12, factorDen: 1)]);
    await usesTap(tester, 'stock-new-item-save');
    expect(find.textContaining('box (12)'), findsOneWidget);
    expect(tester.widget<EditableText>(find.descendant(of: usesKey('stock-unit-0-num'), matching: find.byType(EditableText))).controller.text, '12');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.kept.single.priceCents, 1200);
    expect(shop.held!.units.single.factorNum, 12);
  });

  testWidgets('somebody else added a size: it is told, the typed pack stays and the size is not written over', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop, stored: usesStored());
    await tester.enterText(usesKey('stock-unit-0-num'), '8');
    shop
      ..kept = const [usesSmall, StockVariant(id: 'v-m', values: {'d-size': 'm'}, priceCents: null, active: true, label: 'Size: M')]
      ..held = usesStored(revision: 2);
    await usesTap(tester, 'stock-new-item-save');
    expect(find.textContaining('Size: M'), findsWidgets);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.held!.units.single.factorNum, 8);
    expect(shop.kept, hasLength(2));
  });

  /// The field of how much of the first component goes in.
  final amount = find.descendant(of: find.byWidgetPredicate((w) => w is StockQuantityField && w.fieldKey == 'parts[0].quantity'), matching: find.byType(EditableText));

  /// What is typed there.
  String typed(WidgetTester tester) => tester.widget<EditableText>(amount).controller.text;

  testWidgets('somebody else changed the components: untouched they take the new amount, and the typed pack stays', (tester) async {
    final shop = UsesShop();
    final made = OneItemCompositions()..kept = usesMadeOf('2');
    await usesOpen(tester, shop, stored: usesStored(), made: made);
    expect(typed(tester), '2');
    await tester.enterText(usesKey('stock-unit-0-num'), '8');
    shop.held = usesStored(revision: 2);
    made.kept = usesMadeOf('5', revision: 2);
    await usesTap(tester, 'stock-new-item-save');
    expect(find.textContaining(usesEn.stockItemUseComponents), findsWidgets);
    expect(typed(tester), '5');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.held!.units.single.factorNum, 8);
    expect(made.asked, isEmpty);
  });

  testWidgets('somebody else changed the components the person is typing: it is told, and what was typed stays', (tester) async {
    final shop = UsesShop();
    final made = OneItemCompositions()..kept = usesMadeOf('2');
    await usesOpen(tester, shop, stored: usesStored(), made: made);
    await tester.enterText(amount, '3');
    made.kept = usesMadeOf('5', revision: 2);
    await usesTap(tester, 'stock-new-item-save');
    expect(made.asked, isEmpty);
    expect(typed(tester), '3');
    await usesTap(tester, 'stock-new-item-save');
    expect(made.asked, [(2, 1)]);
  });

  testWidgets('sizes that could not be read are unknown, not none, and are read again', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop, stored: usesStored(), variantsFail: true);
    expect(usesKey('stock-variant-0-d-size'), findsNothing);
    await tester.ensureVisible(usesKey('stock-item-form-variants-failed'));
    await tester.tap(find.descendant(of: usesKey('stock-item-form-variants-failed'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    await settleStock(tester);
    expect(usesKey('stock-variant-0-d-size'), findsOneWidget);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty);
  });

  for (final (width, text) in const [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
    testWidgets('${width.round()} wide, text at ${(text * 100).round()} %: every use opens', (tester) async {
      await usesOpen(tester, UsesShop()..drinks = usesDrinks(), size: Size(width, 900), text: text);
      await usesChoose(tester, 'stock-item-form-group', 'Goods');
      for (final use in ['lots', 'packs', 'variants', 'components']) {
        await usesTap(tester, 'stock-item-use-$use');
      }
      final beside = tester.getRect(usesKey('stock-item-tracking')).left >= tester.getRect(usesKey('stock-item-use-lots')).right;
      expect(beside, width >= 768);
      expect(tester.takeException(), isNull);
    });
  }
}
