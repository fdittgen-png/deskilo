// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every value the server lets a group keep reaches a new item in the form for goods, or is named there as set in the group.
import 'dart:io';

import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/presentation/item_group_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'stock_item_uses_app.dart';

/// The names in `item_group_params()`, as the database has the function now.
List<String> _kept() {
  final sql = File('supabase/schema/functions/item_group_params.sql').readAsStringSync();
  final list = sql.substring(sql.indexOf('array['), sql.indexOf(']', sql.indexOf('array[')));
  return [for (final m in RegExp("'([a-z_]+)'").allMatches(list)) m.group(1)!];
}

/// A value for the parameter [p], as a group would keep it.
Object _value(String p) => switch (p) {
  'default_purchase_unit' || 'default_sale_unit' || 'default_receive_unit' => 'box',
  'weight_basis' => 'net',
  _ when p.endsWith('_factor_den') => 1,
  _ => usesEveryParam[p] ?? 7,
};

/// The one value no screen sets and nothing on the server reads: a price for 100 g. It comes with a configuration file only,
/// and the form does not say that it counts, because it does not.
const _unused = 'weight_basis';

void main() {
  testWidgets('each value of item_group_params() stands at its field or is named as set in the group, in words', (tester) async {
    final all = _kept();
    expect(all.length, greaterThan(30), reason: 'the list was read');
    final shop = UsesShop()..drinks = usesDrinks({for (final p in all) p: _value(p)});
    await usesOpen(tester, shop, rates: const [(id: 'r-1', label: 'Standard', percent: 20)]);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    await usesTap(tester, 'stock-item-form-more');
    final only = tester.widget<Text>(usesKey('stock-item-form-group-only')).data!;
    final lost = [
      for (final p in all)
        // a business without places has no field for the home place; the two parts of a factor are said with their unit
        if (p != _unused && p != ItemGroupParam.homeZone.wire && !p.contains('_factor_'))
          if (usesSource(tester, p) != usesEn.itemGroupFrom('Drinks') && (!only.contains(itemGroupParamLabel(usesEn, p)) || itemGroupParamLabel(usesEn, p) == p)) p,
    ];
    expect(lost, isEmpty);
    expect(only, isNot(contains(_unused)), reason: 'no person reads the name of a column');
  });
}
