// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price the form for goods proposes from what an item costs, the margin of its group and its rounding.
import 'package:deskilo/features/stock/domain/item_groups.dart' show EffectiveParam;
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'stock_item_uses_app.dart';

/// A group that asks for half as much again, rounded up to ten cents.
const _half = {'target_margin_bps': 5000, 'price_rounding': '0.10'};

/// The one rate of a business that charges VAT.
const List<StockVatChoice> _rates = [(id: 'r-20', label: 'Standard 20 %', percent: 20)];

/// What a supplier sells the stored item for: a box for 24.00 unless a test says otherwise.
SupplierItemMapping _article({String id = 'm-1', int cents = 2400, String currency = 'EUR', String unit = 'box', String? variant}) => SupplierItemMapping(
  id: id, revision: 1, supplierId: 's-1', itemId: 'i-1', variantId: variant, articleRef: 'A-1', purchaseUnit: unit, active: true,
  terms: MappingTerms(netPriceCents: cents, priceCurrency: currency),
);

/// What stands in the field [key].
String _typed(WidgetTester tester, String key) =>
    tester.widget<EditableText>(find.descendant(of: usesKey(key), matching: find.byType(EditableText))).controller.text;

/// Types [text] into the field [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(usesKey(key));
  await tester.enterText(usesKey(key), text);
  await settleStock(tester);
}

/// What the form says under the price about its proposal; null where it says nothing.
String? _said(WidgetTester tester) {
  final line = usesKey('stock-item-price-from');
  return line.evaluate().isEmpty ? null : tester.widget<Text>(line).data;
}

void main() {
  testWidgets('a new item in Drinks with a cost of 4.00 is proposed 6.00', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(_half);
    await usesOpen(tester, shop);
    expect(usesKey('stock-item-cost'), findsNothing, reason: 'without a margin nobody is asked for a cost');
    await _type(tester, 'stock-new-item-name', 'Cola');
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    expect(_typed(tester, 'stock-new-item-price'), isEmpty, reason: 'without a cost there is no proposal, and never a zero');
    await _type(tester, 'stock-item-cost', '4');
    expect(_typed(tester, 'stock-new-item-price'), '6.00');
    expect(_said(tester), allOf(contains('4.00'), contains('50'), contains('0.10')));
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.price, 600);
  });

  testWidgets('a price a person typed stays, whatever the group and the cost say, until they take the proposal', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(_half);
    await usesOpen(tester, shop);
    await _type(tester, 'stock-new-item-price', '7');
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    await _type(tester, 'stock-item-cost', '4');
    expect(_typed(tester, 'stock-new-item-price'), '7');
    await _type(tester, 'stock-item-cost', '8');
    expect(_typed(tester, 'stock-new-item-price'), '7');
    await usesTap(tester, 'stock-item-price-use');
    expect(_typed(tester, 'stock-new-item-price'), '12.00');
    expect(usesKey('stock-item-price-use'), findsNothing, reason: 'the two are the same now');
    await _type(tester, 'stock-item-cost', '4');
    expect(_typed(tester, 'stock-new-item-price'), '6.00', reason: 'a taken proposal follows the cost again');
    await _type(tester, 'stock-new-item-price', '');
    expect(_typed(tester, 'stock-new-item-price'), isEmpty, reason: 'a field a person empties is not filled under their hands');
  });

  testWidgets('a proposal leaves with the group it came from', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(_half);
    await usesOpen(tester, shop);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    await _type(tester, 'stock-item-cost', '4');
    await usesChoose(tester, 'stock-item-form-group', 'Goods');
    expect(usesKey('stock-item-cost'), findsNothing);
    expect(_said(tester), isNull);
    expect(_typed(tester, 'stock-new-item-price'), isEmpty);
  });

  testWidgets('in a business that charges VAT the proposal holds the VAT, and says that the cost does not', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(_half);
    await usesOpen(tester, shop, rates: _rates);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    expect(find.text(usesEn.stockItemCostHelpNet), findsOneWidget);
    await _type(tester, 'stock-item-cost', '4');
    expect(_typed(tester, 'stock-new-item-price'), '7.20');
    expect(_said(tester), allOf(contains('before VAT'), contains('20')));
  });

  testWidgets('whoever may not see the finances sees the price field alone, and no buying price is read for them', (tester) async {
    final shop = UsesShop()
      ..drinks = usesDrinks(_half)
      ..articles = [_article()];
    await usesOpen(tester, shop, stored: usesStored(), mayPrices: false);
    expect(usesKey('stock-new-item-price'), findsOneWidget);
    expect(usesKey('stock-item-cost'), findsNothing);
    expect(_said(tester), isNull);
    expect(usesKey('stock-item-price-use'), findsNothing);
    expect(usesKey('stock-item-form-group-only'), findsNothing, reason: 'nothing hints at a margin or a rounding');
    expect(shop.articlesRead, 0);
  });

  testWidgets('a business without VAT registration pays the VAT of its supplier too: it is part of the cost', (tester) async {
    final shop = UsesShop()
      ..drinks = usesDrinks(_half)
      ..effectiveOf = const {'default_purchase_vat_rate_id': EffectiveParam(value: 'r-20', source: 'item')}
      ..articles = [_article()];
    await usesOpen(tester, shop, stored: usesStored(), rates: _rates, chargesVat: false);
    expect(usesKey('stock-item-cost'), findsNothing);
    expect(_said(tester), allOf(contains('4.80'), isNot(contains('before VAT'))), reason: 'a box of six for 24.00 and 4.80 VAT');
    await usesTap(tester, 'stock-item-price-use');
    expect(_typed(tester, 'stock-new-item-price'), '7.20');
  });

  testWidgets('the VAT of the supplier is the one the group names, until another group is chosen', (tester) async {
    final shop = UsesShop()
      ..drinks = usesDrinks({..._half, 'default_purchase_vat_rate_id': 'r-20'})
      ..articles = [_article()];
    await usesOpen(tester, shop, stored: usesStored(), rates: _rates, chargesVat: false);
    expect(_said(tester), contains('4.80'));
  });

  testWidgets('without a known VAT rate of the article the supplier price is not used, and the field asks for it with VAT', (tester) async {
    for (final rate in const [null, 'r-gone']) {
      final shop = UsesShop()
        ..drinks = usesDrinks(_half)
        ..effectiveOf = {if (rate != null) 'default_purchase_vat_rate_id': EffectiveParam(value: rate, source: 'item')}
        ..articles = [_article()];
      await usesOpen(tester, shop, stored: usesStored(), rates: _rates, chargesVat: false);
      expect(_typed(tester, 'stock-item-cost'), isEmpty);
      expect(find.textContaining('With VAT.'), findsOneWidget);
      expect(_said(tester), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a stored item takes the one buying price that is known, and keeps its price until the proposal is taken', (tester) async {
    final shop = UsesShop()
      ..drinks = usesDrinks(_half)
      ..articles = [_article()];
    await usesOpen(tester, shop, stored: usesStored(), rates: _rates);
    expect(usesKey('stock-item-cost'), findsNothing);
    expect(_typed(tester, 'stock-new-item-price'), '15.00');
    expect(_said(tester), contains('4.00'), reason: 'a box of six for 24.00');
    await usesTap(tester, 'stock-item-price-use');
    expect(_typed(tester, 'stock-new-item-price'), '7.20');
  });

  final unknown = <String, List<SupplierItemMapping>>{
    'no buying price': const [],
    'the price of another currency': [_article(currency: 'USD')],
    'the price of a pack nobody said the content of': [_article(unit: 'pallet')],
    'the price of a size': [_article(variant: 'v-s')],
    'several buying prices': [_article(), _article(id: 'm-2', cents: 2000)],
  };
  for (final MapEntry(key: name, value: articles) in unknown.entries) {
    testWidgets('$name: the person is asked, and nothing is proposed before', (tester) async {
      final shop = UsesShop()
        ..drinks = usesDrinks(_half)
        ..articles = articles;
      await usesOpen(tester, shop, stored: usesStored());
      expect(_typed(tester, 'stock-item-cost'), isEmpty);
      expect(_said(tester), isNull);
      expect(usesKey('stock-item-price-use'), findsNothing);
      expect(usesKey('stock-item-cost-several'), articles.length > 1 ? findsOneWidget : findsNothing);
      await _type(tester, 'stock-item-cost', '4');
      expect(_said(tester), contains('4.00'));
      expect(_typed(tester, 'stock-new-item-price'), '15.00');
    });
  }
}
