// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The group of an item in its form: the VAT rate and the home place it gives, why a group was refused, and what is said when
// somebody else moved the item to another group while the form was open.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'stock_item_uses_app.dart';

/// The rates in use, the business's standard one first.
const List<StockVatChoice> _rates = [(id: 'r-20', label: 'Standard 20 %', percent: 20), (id: 'r-5', label: 'Reduced 5.5 %', percent: 5.5), (id: 'r-10', label: 'Middle 10 %', percent: 10)];

/// Two places goods can be at, so that none is proposed by itself.
const _homes = [
  StockPlaceConfig(id: 'p-1', revision: 1, kind: 'zone', code: 'A', name: 'Shelf', barcode: null, parentId: null, active: true, virtual: false),
  StockPlaceConfig(id: 'p-2', revision: 1, kind: 'zone', code: 'B', name: 'Cellar', barcode: null, parentId: null, active: true, virtual: false),
];

/// The groups with Food beside Drinks: it follows expiry dates and counts in boxes.
List<ItemGroup> _withFood() => [
  ...usesDrinks(),
  const ItemGroup(id: 'g-food', parentId: null, name: 'Food', revision: 1, params: {'tracking': 'expiry', 'shelf_life_days': 30, 'inventory_unit': 'box'}, items: 0),
];

/// What the list [key] has chosen.
String? _chosen(WidgetTester tester, String key) => tester.widget<AppDropdownField<String?>>(usesKey(key)).value;

/// Types the name and the price of a new cola and puts it into Drinks.
Future<void> _cola(WidgetTester tester) async {
  await tester.enterText(usesKey('stock-new-item-name'), 'Cola');
  await tester.enterText(usesKey('stock-new-item-price'), '2');
  await usesChoose(tester, 'stock-item-form-group', 'Drinks');
}

void main() {
  /// The sentence that names the missing rights.
  final finances = usesEn.stockItemGroupFinances(usesEn.permManageServices, usesEn.permViewFinances);
  for (final (name, refusal, reason) in [
    ('groups that are switched off', const PostgrestException(message: 'item groups are off in this business', code: DkCode.dkg01), usesEn.refusalStockOff),
    ('an item that is gone', const PostgrestException(message: 'not an item of this business', code: DkCode.dkg04), usesEn.refusalStockItem),
    ('a defect', const Defect('broken'), causeUnknown(usesEn, '').trim()),
  ]) {
    testWidgets('$name: the refused group says that, not a missing right, and what is saved', (tester) async {
      final shop = UsesShop()
        ..drinks = usesDrinks()
        ..refusesGroup = refusal;
      await usesOpen(tester, shop, mayPrices: false);
      await _cola(tester);
      await usesTap(tester, 'stock-new-item-save');
      expect(find.textContaining(finances), findsNothing);
      expect(find.textContaining(reason), findsOneWidget);
      expect(find.textContaining('Saved: ${usesEn.stockItemPartItem}'), findsOneWidget);
      expect(shop.held!.sellable, isFalse);
    });
  }

  testWidgets('the rate of the group goes before the standard one and the last one, and is not sent as the own', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(const {'vat_rate_id': 'r-5'});
    await usesOpen(tester, shop, rates: _rates, lastRate: 'r-10');
    expect(_chosen(tester, 'stock-new-item-vat'), 'r-10');
    await _cola(tester);
    expect(_chosen(tester, 'stock-new-item-vat'), 'r-5');
    expect(usesSource(tester, 'vat_rate_id'), usesEn.itemGroupFrom('Drinks'));
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.made, 1);
    expect(shop.asked!.vatRateId, isNull, reason: 'the item follows its group');
    expect(shop.group, 'g-drinks');
  });

  testWidgets('a rate the person chose is the own one and is sent', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(const {'vat_rate_id': 'r-5'});
    await usesOpen(tester, shop, rates: _rates);
    await _cola(tester);
    await usesChoose(tester, 'stock-new-item-vat', 'Middle 10 %');
    expect(usesSource(tester, 'vat_rate_id'), usesEn.itemGroupOwn);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.asked!.vatRateId, 'r-10');
  });

  testWidgets('a rate of the group that is no longer in use is said, and no other one stands in its place', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(const {'vat_rate_id': 'r-old'});
    await usesOpen(tester, shop, rates: _rates);
    expect(usesKey('stock-item-form-rate-gone'), findsNothing);
    await _cola(tester);
    expect(_chosen(tester, 'stock-new-item-vat'), isNull);
    expect(usesSource(tester, 'vat_rate_id'), usesEn.itemGroupFrom('Drinks'));
    expect(usesKey('stock-item-form-rate-gone'), findsOneWidget);
    await usesChoose(tester, 'stock-new-item-vat', 'Middle 10 %');
    expect(usesKey('stock-item-form-rate-gone'), findsNothing);
    await usesTap(tester, 'stock-item-use-group-vat_rate_id');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.asked!.vatRateId, isNull, reason: 'the server counts the rate of the group');
  });

  testWidgets('the home place of the group is proposed for a new item and sent', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(const {'home_zone_id': 'p-2'});
    await usesOpen(tester, shop, homes: _homes);
    expect(_chosen(tester, 'stock-new-item-home'), isNull);
    await _cola(tester);
    expect(_chosen(tester, 'stock-new-item-home'), 'p-2');
    expect(usesSource(tester, 'home_zone_id'), usesEn.itemGroupFrom('Drinks'));
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.asked!.homeLocationId, 'p-2');
  });

  testWidgets('a stored item is not proposed the home place of its group', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(const {'home_zone_id': 'p-2'});
    await usesOpen(tester, shop, stored: usesStored(), homes: _homes);
    expect(_chosen(tester, 'stock-new-item-home'), isNull);
    expect(usesSource(tester, 'home_zone_id'), isNull);
  });

  /// Somebody else moves the stored item to Food, which follows expiry dates and counts in boxes.
  void toFood(UsesShop shop) => shop
    ..group = 'g-food'
    ..effectiveOf = const {
      'tracking': EffectiveParam(value: 'expiry', source: 'group', group: 'Food'),
      'shelf_life_days': EffectiveParam(value: 30, source: 'group', group: 'Food'),
      'inventory_unit': EffectiveParam(value: 'box', source: 'group', group: 'Food'),
    }
    ..held = StockItemConfig(
      itemId: 'i-1', revision: 2, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'box', tracking: 'expiry',
      shelfLifeDays: 30, units: const [usesPack], codes: usesStored().codes,
    );

  testWidgets('somebody else moved the item to another group: it is named with its values, and what was typed stays', (tester) async {
    final shop = UsesShop()..drinks = _withFood();
    await usesOpen(tester, shop, stored: usesStored());
    await tester.enterText(usesKey('stock-unit-0-num'), '8');
    toFood(shop);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty);
    expect(find.textContaining(usesEn.labelWithValue(usesEn.taxRefGroup, 'Food')), findsOneWidget);
    expect(_chosen(tester, 'stock-item-form-group'), 'g-food');
    expect(usesFollowed(tester), isTrue);
    for (final parameter in ['tracking', 'shelf_life_days', 'inventory_unit']) {
      expect(usesSource(tester, parameter), usesEn.itemGroupFrom('Food'), reason: parameter);
    }
    expect(find.text('8'), findsOneWidget);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, ['settings sellable=true'], reason: 'the item is not moved back');
    expect(shop.group, 'g-food');
    expect(shop.held!.units.single.factorNum, 8);
    expect(shop.held!.tracking, 'expiry');
  });

  testWidgets('a group the person chose stays although somebody else chose another one, and the next save sends it', (tester) async {
    final shop = UsesShop()..drinks = _withFood();
    await usesOpen(tester, shop, stored: usesStored());
    await usesChoose(tester, 'stock-item-form-group', 'Goods');
    toFood(shop);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty);
    expect(find.textContaining(usesEn.labelWithValue(usesEn.taxRefGroup, 'Food')), findsOneWidget);
    expect(_chosen(tester, 'stock-item-form-group'), 'g-goods');
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log.first, 'group');
    expect(shop.group, 'g-goods');
  });
}
