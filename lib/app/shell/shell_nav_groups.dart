// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The groups of the business's navigation, as data: the drawer and the
// desk's sidebar open a group in place, the desk's rail as a flyout. One
// table, rendered three ways and named by the breadcrumb; never a second one.
// #4836 — a group's daily pages stand directly under it; what is read
// (Reports) and what is configured (Setup) fold one level down. A group is
// the whole map of its pages: a page the main activities show is in its
// group too.
import 'package:flutter/material.dart';

import '../../features/sessions/domain/studio_pages.dart';
import '../../l10n/app_localizations.dart';
import 'shell_cash_entries.dart';
import 'shell_drawer_entries.dart';
import 'shell_nav_entries.dart';
import 'shell_sales_entries.dart';
import 'shell_session_entries.dart';
import 'shell_stock_entries.dart';

/// One titled group of entries, with its second levels.
@immutable
class NavGroup {
  const NavGroup(
    this.id,
    this.title,
    this.icon,
    this.entries, {
    this.sub = const [],
  });

  /// A second level of a group (Reports, Setup): a fold quieter than its
  /// group, without an icon.
  const NavGroup.level(this.id, this.title, this.entries)
    : icon = null,
      sub = const [];

  final String id;
  final String title;

  /// Null for a second level.
  final IconData? icon;
  final List<DrawerEntry> entries;
  final List<NavGroup> sub;

  /// No entry here or in a level: the group is not shown.
  bool get isEmpty => entries.isEmpty && sub.every((g) => g.isEmpty);

  /// Every entry it holds, in menu order: its own, then each level's.
  List<DrawerEntry> get everyEntry => [
    ...entries,
    for (final g in sub) ...g.everyEntry,
  ];

  /// Whether the page shown now is inside: its one owning entry is here or
  /// in a level, or its route is placed on the group itself.
  bool holds(NavActive active) =>
      id == active.place ||
      entries.any((e) => e.key == active.entry) ||
      sub.any((g) => g.holds(active));

  /// Whether it is shown open, the same in every rendering: where the person
  /// is, unless the page is one of the main activities (#4620), which opens
  /// the menu itself and leaves the group as the person left it.
  bool opensAt(NavActive active) => !active.shortcut && holds(active);
}

/// #4836 — the page shown now, as every rendering of the menu marks it: the
/// key of the ONE entry that owns it (`RouteOwner.entry`, route_ownership.dart;
/// null when none is offered) and the place its route declares (a group's id
/// for a route placed on a group), and whether that entry is also a row of
/// the first level ([shortcut]: a main activity, #4620). Exactly one row is
/// highlighted: the group's row while its group is open, otherwise the
/// first level's.
typedef NavActive = ({String? entry, String? place, bool shortcut});

/// The member's row of the classes to book (shell_nav_entries.dart).
const _bookClass = 'drawer-nav-classes';

/// One group of the menu: its entries by level, as drawer keys.
typedef _GroupSpec = ({
  String id,
  String title,
  IconData icon,
  List<String> operations,
  List<String> reports,
  List<String> setup,
});

/// The menu's groups below Reporting, in order.
List<_GroupSpec> _groupSpecs(AppLocalizations labels) {
  // The group [id] with its entries under each level; a level not named is empty.
  _GroupSpec group(
    String id,
    String title,
    IconData icon, {
    List<String> operations = const [],
    List<String> reports = const [],
    List<String> setup = const [],
  }) => (
    id: id,
    title: title,
    icon: icon,
    operations: operations,
    reports: reports,
    setup: setup,
  );

  return [
    group(
      'people',
      labels.uxNavPeople,
      Icons.group_outlined,
      operations: ['drawer-members', 'drawer-employees'],
      setup: ['drawer-roles', 'drawer-nfc-config'],
    ),
    // #4620 -- the classes and appointments: what is booked and given, then what the staff set up.
    group(
      'studio',
      labels.featureSessionsTitle,
      Icons.self_improvement_outlined,
      operations: [
        _bookClass,
        'drawer-session-roster',
        'drawer-session-my-rooms',
        'drawer-session-customers',
        'drawer-session-planner',
        'drawer-session-timetable',
      ],
      setup: ['drawer-session-rooms', 'drawer-session-practitioners', 'drawer-session-products'],
    ),
    group(
      'sales',
      labels.uxNavSales,
      Icons.sell_outlined,
      operations: [
        'drawer-quotes',
        'drawer-orders',
        'drawer-projects',
        'drawer-invoices',
        'drawer-till',
        'drawer-till-drawer',
        'drawer-engagements',
        'drawer-guest-passes',
        'drawer-billing-customers',
      ],
      reports: ['drawer-invoice-register'],
      setup: [
        'drawer-services',
        'drawer-accessories',
        'drawer-billing',
        'drawer-space-rental',
        'drawer-payment-methods',
        'drawer-payment-config',
      ],
    ),
    group(
      'purchases',
      labels.navPurchasesGroup,
      Icons.shopping_cart_outlined,
      operations: [
        'drawer-purchases',
        'drawer-purchase-orders',
        'drawer-purchase-approvals',
        'drawer-purchases-to-pay',
        'drawer-suppliers',
        'drawer-recurring-costs',
        'drawer-fee-statements',
      ],
    ),
    // Every item, stock, warehouse and logistics page and setting, in one
    // group directly below Purchases, and only there.
    group(
      'stock',
      labels.permModuleStock,
      Icons.inventory_2_outlined,
      operations: [
        'drawer-stock',
        'drawer-stock-transfers',
        'drawer-stock-counts',
        'drawer-stock-cycle-counts',
        'drawer-stock-reorder',
        'drawer-stock-items',
      ],
      reports: ['drawer-stock-value', 'drawer-stock-expiry'],
      setup: [
        'drawer-stock-places',
        'drawer-stock-units',
        'drawer-stock-groups',
        'drawer-stock-settings',
      ],
    ),
    // The cash page on a phone, its doors at the desk; then the books.
    group(
      'finance',
      labels.uxNavFinance,
      Icons.receipt_long_outlined,
      operations: [
        'drawer-cash',
        'drawer-cash-in-out',
        'drawer-bank-statements',
        'drawer-accounting',
        'drawer-vat-declarations',
      ],
      reports: ['drawer-accounting-export'],
      setup: ['drawer-vat', 'drawer-book-chart', 'drawer-legal-identity'],
    ),
    group(
      'workspace',
      labels.uxNavWorkspace,
      Icons.business_outlined,
      operations: [
        'drawer-setup-guide',
        'drawer-master-data',
        'drawer-availability',
      ],
    ),
  ];
}

/// [spec] as a group of the entries [pick] finds: its daily pages directly,
/// then Reports and Setup, each only while it holds an entry for this person.
/// A group that would show one kind of page only lists them directly, under
/// no fold (#4622 rule 2).
NavGroup _grouped(
  _GroupSpec spec,
  AppLocalizations labels,
  List<DrawerEntry> Function(List<String>) pick,
) {
  final pages = pick(spec.operations);
  final folds = [
    NavGroup.level('${spec.id}-reports', labels.uxReportsTitle, pick(spec.reports)),
    NavGroup.level('${spec.id}-setup', labels.navLevelSetup, pick(spec.setup)),
  ].where((level) => !level.isEmpty).toList();
  return pages.isEmpty && folds.length < 2
      ? NavGroup(spec.id, spec.title, spec.icon, [
          for (final level in folds) ...level.entries,
        ])
      : folds.isEmpty
      ? NavGroup(spec.id, spec.title, spec.icon, pages)
      : NavGroup(spec.id, spec.title, spec.icon, pages, sub: folds);
}

/// The groups after the destinations, in menu order: reporting, people,
/// studio, sales, purchases, stock, finance, workspace. Each names its entries by
/// key under the level they belong to, in the order they are shown, and
/// holds only those [entries] offers this person: a financial permission
/// does not depend on an unrelated administration door. An entry among the
/// main activities (#4620) is in its group too (#4836).
List<NavGroup> navGroupsOf(
  DrawerEntries entries, {
  required List<DrawerEntry> administration,
  required List<DrawerEntry> reporting,
}) {
  final labels = entries.l10n;
  final offered = {
    for (final e in [
      ...entries.money(),
      ...entries.salesPages(),
      ...entries.stockPages(),
      ...entries.sessionPages(),
      // #4836 — the classes to book are a page of the studio too, where the
      // studio shows: its breadcrumb is the studio's path.
      if (studioPagesShown(entries.features, entries.permissions))
        ...entries.navTableEntries().where((e) => e.key == _bookClass),
      ...entries.cashPages(),
      ...entries.accounting(),
      ...administration,
    ])
      e.key: e,
  };
  List<DrawerEntry> pick(List<String> keys) => [
    for (final key in keys) ?offered[key],
  ];
  return [
    // The reports of the whole business, one list.
    NavGroup(
      'reporting',
      labels.uxNavReporting,
      Icons.analytics_outlined,
      reporting,
    ),
    for (final spec in _groupSpecs(labels)) _grouped(spec, labels, pick),
  ];
}
