// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4299 -- the Stock group of the navigation: directly below Purchases, holding
// every stock and item page, and no stock or item route is placed in another
// group. A page that appears under another group, or a Stock entry that drifts
// away from Purchases, fails here with the sentence that says which. Inside the
// group every entry stands under one of its second levels: the daily pages
// under operations, the value and the expiry under reports, the places, the
// units, the groups and the settings under setup.
import 'dart:io';

import 'package:deskilo/app/route_classes.dart';
import 'package:flutter_test/flutter_test.dart';

/// The group ids of `navGroupsOf`, in menu order: every `group('<id>'` or
/// `NavGroup('<id>'` of the list.
List<String> _groupOrder(String source) => [
  for (final m in RegExp(r"\b(?:group|NavGroup)\(\s*'(\w+)',").allMatches(source)) m.group(1)!,
];

/// The declaration of the group [id]: from its id to the next group's.
String _declaration(String source, String id) {
  final start = RegExp("\\bgroup\\(\\s*'$id',").firstMatch(source)!.end;
  final next = RegExp(r"\b(?:group|NavGroup)\(\s*'").firstMatch(source.substring(start));
  return source.substring(start, next == null ? source.length : start + next.start);
}

/// The entry keys the declaration [group] lists under [level].
List<String> _level(String group, String level) => [
  for (final m in RegExp(r"'(drawer-[\w-]+)'").allMatches(RegExp('$level: \\[(.*?)\\]', dotAll: true).firstMatch(group)!.group(1)!))
    m.group(1)!,
];

void main() {
  final groups = File('lib/app/shell/shell_nav_groups.dart').readAsStringSync();

  test('the Stock group sits directly below Purchases', () {
    final order = _groupOrder(groups);
    final purchases = order.indexOf('purchases');
    expect(purchases, isNonNegative);
    expect(order.indexOf('stock'), purchases + 1, reason: 'Stock is the group directly after purchases: $order');
  });

  test('no stock or item route is placed outside the Stock group', () {
    final stray = [
      for (final r in routeRules)
        if ((r.pattern == '/stock' || r.pattern.startsWith('/stock/')) && !(r.place ?? '').startsWith('drawer-stock'))
          '${r.pattern} -> ${r.place}',
    ];
    expect(stray, isEmpty, reason: 'a /stock route whose place is outside the Stock group');
    final foreign = [
      for (final r in routeRules)
        if (!(r.pattern == '/stock' || r.pattern.startsWith('/stock/')) && (r.place ?? '').startsWith('drawer-stock'))
          '${r.pattern} -> ${r.place}',
    ];
    expect(foreign, isEmpty, reason: 'a page outside /stock placed in the Stock group');
  });

  test('every stock entry is picked by the Stock group and by no other', () {
    final stock = _declaration(groups, 'stock');
    final inStock = RegExp(r"'(drawer-stock[\w-]*)'").allMatches(stock).map((m) => m.group(1)!).toSet();
    final everywhere = RegExp(r"'(drawer-stock[\w-]*)'").allMatches(groups).map((m) => m.group(1)!).toList();
    expect(inStock, isNotEmpty);
    expect(everywhere.length, inStock.length, reason: 'a stock entry is also picked by another group');
    final entries = File('lib/app/shell/shell_stock_entries.dart').readAsStringSync();
    final defined = RegExp(r"DrawerEntry\(\s*'(drawer-stock[\w-]*)'").allMatches(entries).map((m) => m.group(1)!).toSet();
    expect(inStock, defined, reason: 'the entries the Stock group picks are the ones the stock entries define');
  });

  test('every stock entry stands under its second level', () {
    final stock = _declaration(groups, 'stock');
    expect(_level(stock, 'operations'), [
      'drawer-stock',
      'drawer-stock-movements',
      'drawer-stock-transfers',
      'drawer-stock-counts',
      'drawer-stock-cycle-counts',
      'drawer-stock-reorder',
      'drawer-stock-items',
    ]);
    expect(_level(stock, 'reports'), ['drawer-stock-value', 'drawer-stock-expiry']);
    expect(_level(stock, 'setup'), ['drawer-stock-places', 'drawer-stock-units', 'drawer-stock-groups', 'drawer-stock-settings']);
  });
}
