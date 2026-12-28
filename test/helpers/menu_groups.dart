// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business menu as a person opens it, in the drawer and in the sidebar:
// a group, its daily pages directly under it, and its folds (reports, setup)
// that open when asked (#4836). A group whose entries are all of one kind
// has no fold to open.
import 'package:deskilo/app/shell/shell_drawer_tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The group, or the second level, [id] of the drawer or the sidebar.
Finder menuGroup(String id) =>
    find.byWidgetPredicate((w) => w is DrawerGroup && w.id == id);

/// The ids of the folds (Reports, Setup) the group [id] shows, in menu order.
List<String> menuLevelsOf(WidgetTester tester, String id) => [
  for (final level in tester.widgetList<DrawerGroup>(
    find.descendant(of: menuGroup(id), matching: find.byType(DrawerGroup)),
  ))
    level.id,
];

/// The keys of the entries built directly under the group or level [id], in
/// menu order: those of a level inside it are that level's.
List<String> menuEntriesOf(WidgetTester tester, String id) {
  final inLevels = {
    for (final level in menuLevelsOf(tester, id))
      ...find
          .descendant(of: menuGroup(level), matching: find.byType(DrawerTile))
          .evaluate()
          .map((e) => (e.widget as DrawerTile).entry.key),
  };
  return [
    for (final e
        in find
            .descendant(of: menuGroup(id), matching: find.byType(DrawerTile))
            .evaluate())
      if (!inLevels.contains((e.widget as DrawerTile).entry.key))
        (e.widget as DrawerTile).entry.key,
  ];
}

/// The id of the group or fold the entry [key] is drawn in; null while the
/// entry is not built in one (a main activity's row of the first level is in
/// none, #4836).
String? menuPlaceOf(WidgetTester tester, String key) {
  final holder = find.ancestor(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(DrawerGroup),
  );
  if (holder.evaluate().isEmpty) return null;
  return tester.widget<DrawerGroup>(holder.first).id;
}

/// Whether the group [id] shows anything: a group that holds no entry for
/// this person draws no heading.
bool menuGroupShown(String id) => find
    .descendant(of: menuGroup(id), matching: find.byType(ExpansionTile))
    .evaluate()
    .isNotEmpty;

bool _isOpen(Finder group) => find
    .descendant(
      of: group,
      matching: find.byWidgetPredicate(
        (w) => w is DrawerTile || w is DrawerGroup,
      ),
    )
    .evaluate()
    .isNotEmpty;

/// Opens the group or level [id] where it is folded, by its heading. Fixed
/// frames, not a settle: a page beside the menu may animate without end.
Future<void> openMenuGroup(WidgetTester tester, String id) async {
  final group = menuGroup(id);
  expect(group, findsOneWidget, reason: 'the menu has no group $id');
  if (_isOpen(group)) return;
  final title = tester.widget<DrawerGroup>(group).title;
  final heading = find.descendant(of: group, matching: find.text(title)).first;
  await tester.ensureVisible(heading);
  await tester.pump();
  await tester.tap(heading);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Opens the group [id] and every second level inside it: each entry it
/// holds for this person is then built.
Future<void> openMenuGroupWhole(WidgetTester tester, String id) async {
  await openMenuGroup(tester, id);
  for (final level in menuLevelsOf(tester, id)) {
    await openMenuGroup(tester, level);
  }
}

/// The tree the menu shows who holds every right in a business with every
/// feature: group by group, a group that lists its entries directly as a
/// list, one with folds as a map from its own id (its daily pages) and each
/// fold's id to their entries (keys without `drawer-`). A main activity's page
/// is in its group too (#4836). At the [desk] the cash page's doors stand
/// where a phone keeps the page.
Map<String, Object> menuTargetTree({required bool desk}) => {
  'reporting': [
    'reports-finance',
    'reports-documents',
    'bi',
    'site-figures',
    'reports-templates',
  ],
  'people': {
    'people': ['members', 'employees'],
    'people-setup': ['roles', 'nfc-config'],
  },
  // #3636 -- the week planner is a daily page of the studio; its setup holds the resources and the products.
  // #4836 -- the classes to book are its page too, first.
  'studio': {
    'studio': ['nav-classes', 'session-roster', 'session-my-rooms', 'session-customers', 'session-planner', 'session-timetable'],
    'studio-setup': ['session-rooms', 'session-practitioners', 'session-products'],
  },
  'sales': {
    'sales': [
      'quotes',
      'orders', // #4623
      'projects', // #5012
      'invoices',
      'till',
      'till-drawer',
      'engagements',
      'guest-passes',
      'billing-customers',
    ],
    'sales-reports': ['invoice-register'],
    'sales-setup': [
      'services',
      'accessories',
      'billing',
      'space-rental',
      'payment-methods',
      'payment-config',
    ],
  },
  'purchases': [
    'purchases',
    'purchase-orders',
    'purchase-approvals',
    'purchases-to-pay',
    'suppliers',
    'recurring-costs',
    'fee-statements',
  ],
  'stock': {
    'stock': [
      'stock',
      'stock-transfers',
      'stock-counts',
      'stock-cycle-counts',
      'stock-reorder',
      'stock-items',
    ],
    'stock-reports': ['stock-value', 'stock-expiry'],
    'stock-setup': [
      'stock-places',
      'stock-units',
      'stock-groups',
      'stock-settings',
    ],
  },
  'finance': {
    'finance': [
      if (desk) ...['cash-in-out', 'bank-statements'] else 'cash',
      'accounting',
      'vat-declarations',
    ],
    'finance-reports': ['accounting-export'],
    'finance-setup': ['vat', 'book-chart', 'legal-identity'],
  },
  'workspace': ['setup-guide', 'master-data', 'availability'],
};

String _bare(String key) => key.replaceFirst('drawer-', '');

/// The tree the drawer or the sidebar draws, read after opening every group
/// and fold: the same shape as [menuTargetTree].
Future<Map<String, Object>> menuTreeDrawn(WidgetTester tester) async {
  final groups = [
    for (final g in tester.widgetList<DrawerGroup>(find.byType(DrawerGroup)))
      if (g.icon != null && (g.entries.isNotEmpty || g.after.isNotEmpty)) g.id,
  ];
  final tree = <String, Object>{};
  for (final id in groups) {
    await openMenuGroupWhole(tester, id);
    final levels = menuLevelsOf(tester, id);
    final pages = menuEntriesOf(tester, id).map(_bare).toList();
    tree[id] = levels.isEmpty
        ? pages
        : {
            if (pages.isNotEmpty) id: pages,
            for (final level in levels)
              level: menuEntriesOf(tester, level).map(_bare).toList(),
          };
  }
  return tree;
}
