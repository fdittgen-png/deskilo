// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An item keeps what it has when somebody changes something else in its form: a home place or a size no longer in use.
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter_test/flutter_test.dart';

import 'stock_item_uses_app.dart';

const _home = 'stock-new-item-home';

/// A shelf, in use or not.
StockPlaceConfig _shelf({required bool active}) => StockPlaceConfig(id: 'p-1', revision: 1, kind: 'zone', code: 'A', name: 'Shelf', barcode: null, parentId: null, active: active, virtual: false);

/// Changes the price and saves.
Future<void> _otherPrice(WidgetTester tester) async {
  await tester.enterText(usesKey('stock-new-item-price'), '16');
  await usesTap(tester, 'stock-new-item-save');
}

/// A shop whose item costs 15.
UsesShop _shop() => UsesShop()
  ..drinks = const []
  ..price = 1500;

void main() {
  for (final (what, homes) in [
    ('switched off', [_shelf(active: false)]),
    ('no longer among the places', const <StockPlaceConfig>[]),
  ]) {
    testWidgets('a home place that is $what is shown and stays when the price is changed', (tester) async {
      final shop = _shop();
      await usesOpen(tester, shop, stored: usesStored(), homes: homes, home: 'p-1');
      expect(tester.takeException(), isNull);
      final field = tester.widget<AppDropdownField<String?>>(usesKey(_home));
      expect(field.value, 'p-1');
      expect([for (final i in field.items) i.$1], contains('p-1'));
      await _otherPrice(tester);
      expect(shop.log, ['service 1600'], reason: 'nothing is said of the home place');
    });
  }

  testWidgets('a size that is not in use stays when the price is changed', (tester) async {
    final shop = _shop();
    const off = StockVariant(id: 'v-m', values: {'d-size': 'm'}, priceCents: null, active: false, label: 'Size: M');
    await usesOpen(tester, shop, stored: usesStored(), sizes: const [usesSmall, off]);
    await _otherPrice(tester);
    expect(shop.log, ['service 1600']);
    expect([for (final v in shop.kept) (v.id, v.active)], [('v-s', true), ('v-m', false)]);
  });
}
