// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The unit an item is bought in, in the form for goods: it stands under "bought", follows the group or is the item's own,
// and is saved with the rest.
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/measure_unit_text.dart';
import 'package:flutter_test/flutter_test.dart';

import 'stock_item_uses_app.dart';

const _field = 'stock-item-form-purchase-unit';
const _parameter = 'default_purchase_unit';

/// Kilogram, as the list says it.
final _kilo = measureUnitName(usesEn, pickableUnits(builtInUnits, unitsOn: false).firstWhere((u) => u.code == 'kg'));

/// The unit the field shows.
String? _shown(WidgetTester tester) => tester.widget<AppDropdownField<String>>(usesKey(_field)).value;

/// Saves the form.
Future<void> _save(WidgetTester tester) => usesTap(tester, 'stock-new-item-save');

void main() {
  testWidgets('the unit it is bought in is chosen under "bought" and saved as the item\'s own, the unit it is sold in untouched', (tester) async {
    final shop = UsesShop()..drinks = const [];
    await usesOpen(tester, shop, stored: usesStored());
    expect(_shown(tester), 'piece', reason: 'without a group it is bought in the unit it is counted in');
    expect(usesSource(tester, _parameter), isNull, reason: 'no group says anything of it');
    await usesChoose(tester, _field, _kilo);
    await _save(tester);
    expect(shop.log, ['units {purchase: {unit: kg}}']);
  });

  testWidgets('it follows the group, and one of its own is given back to it', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(const {_parameter: 'kg'});
    await usesOpen(tester, shop, stored: usesStored(ownPurchase: const OwnUnit(unit: 'box', factorNum: 6, factorDen: 1)));
    expect(_shown(tester), 'box');
    expect(usesSource(tester, _parameter), usesEn.itemGroupOwn);
    await usesChoose(tester, _field, _kilo);
    expect(usesSource(tester, _parameter), usesEn.itemGroupFrom('Drinks'));
    await _save(tester);
    expect(shop.log, ['units {purchase: null}']);
  });

  testWidgets('an own unit with its factor stays when something else is changed', (tester) async {
    final shop = UsesShop()
      ..drinks = const []
      ..price = 1500;
    await usesOpen(tester, shop, stored: usesStored(ownPurchase: const OwnUnit(unit: 'box', factorNum: 6, factorDen: 1)));
    await tester.enterText(usesKey('stock-new-item-price'), '16');
    await _save(tester);
    expect(shop.log, ['service 1600']);
    expect(shop.held?.ownPurchase?.factorNum, 6);
  });

  testWidgets('an item that is not bought asks for no unit to buy it in', (tester) async {
    await usesOpen(tester, UsesShop()..drinks = const [], stored: usesStored());
    await usesTap(tester, 'stock-item-form-bought');
    expect(usesKey(_field), findsNothing);
  });
}
