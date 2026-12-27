// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business menu as one table from (features, permissions) to a tree:
// a group lists its daily pages directly and folds what is read (reports)
// and what is configured (setup) one level down, in that order (#4836); a
// fold is there only while it holds an entry for this person, a group whose
// entries are all of one kind lists them directly, and every entry the menu
// offered before the levels is placed exactly once, a main activity's page
// in its group too.
import 'package:deskilo/app/shell/shell_cash_entries.dart';
import 'package:deskilo/app/shell/shell_destinations.dart';
import 'package:deskilo/app/shell/shell_drawer_entries.dart';
import 'package:deskilo/app/shell/shell_nav_entries.dart';
import 'package:deskilo/app/shell/shell_nav_groups.dart';
import 'package:deskilo/app/shell/shell_sales_entries.dart';
import 'package:deskilo/app/shell/shell_session_entries.dart';
import 'package:deskilo/app/shell/shell_stock_entries.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/domain/studio_pages.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/pump_app.dart';

final _everyFeature = WorkspaceFeature.values.toSet();

/// The classes to book, a destination of the table (shell_destinations.dart).
const _classes = ShellNav('classes', ShellBranch.messages, location: Routes.sessionBooking);
final _everyRight = WorkspacePermission.values.toSet();

/// The entry keys of the one-level menu, group by group, as it stood before
/// the second levels: each is still offered, and placed exactly once.
const _keysBefore = <String>{
  'drawer-reports-finance',
  'drawer-reports-documents',
  'drawer-bi',
  'drawer-site-figures', // the sites side by side
  'drawer-reports-templates',
  'drawer-members',
  'drawer-employees',
  'drawer-roles',
  'drawer-nfc-config',
  'drawer-invoices',
  'drawer-invoice-register',
  'drawer-till',
  'drawer-till-drawer',
  'drawer-quotes',
  'drawer-orders', // #4623
  'drawer-projects', // #5012
  'drawer-engagements',
  'drawer-billing-customers',
  'drawer-services',
  'drawer-guest-passes',
  'drawer-accessories',
  'drawer-billing',
  'drawer-payment-methods',
  'drawer-payment-config',
  'drawer-purchases',
  'drawer-suppliers',
  'drawer-recurring-costs', // what the business pays regularly
  'drawer-fee-statements', // the freelance teachers' fees
  'drawer-purchase-orders',
  'drawer-purchase-approvals',
  'drawer-purchases-to-pay',
  'drawer-stock',
  'drawer-stock-transfers',
  'drawer-stock-counts',
  'drawer-stock-reorder',
  'drawer-stock-value',
  'drawer-stock-cycle-counts',
  'drawer-stock-expiry',
  'drawer-stock-units',
  'drawer-stock-groups',
  'drawer-stock-items',
  'drawer-stock-places',
  'drawer-stock-settings',
  'drawer-cash',
  'drawer-cash-in-out',
  'drawer-bank-statements',
  'drawer-accounting',
  'drawer-accounting-export',
  'drawer-vat',
  'drawer-vat-declarations',
  'drawer-book-chart', // #4645
  'drawer-space-rental', // #4690
  'drawer-legal-identity',
  'drawer-setup-guide',
  'drawer-master-data',
  'drawer-availability',
  // #4620 -- the studio group; #4836 -- the classes to book are its page too.
  'drawer-nav-classes',
  'drawer-session-roster',
  'drawer-session-my-rooms',
  // the studio's customers.
  'drawer-session-customers',
  'drawer-session-timetable',
  'drawer-session-rooms',
  'drawer-session-practitioners',
  'drawer-session-products',
  // #3636 -- the week planner.
  'drawer-session-planner',
};

/// The menu's table for one person, and the keys its sources offer them.
typedef _Menu = ({List<NavGroup> groups, Set<String> offered});

Future<_Menu> _menu(
  WidgetTester tester, {
  Set<WorkspaceFeature>? features,
  Set<WorkspacePermission>? permissions,
  required bool desk,
  // #4655 -- who holds every right is the owner here: the legal identity is the owner's
  bool? owner,
}) async {
  late _Menu menu;
  await pumpApp(
    tester,
    Builder(
      // A new key each time: the table is read again for the next person.
      key: UniqueKey(),
      builder: (context) {
        final entries = DrawerEntries(
          context: context,
          features: features ?? _everyFeature,
          permissions: permissions ?? _everyRight,
          actsAsOwner: owner ?? permissions == null,
          accountMenu: false,
          permanent: desk,
          visibleBranches: const [],
          // #4836 -- the member's classes row, which the studio lists too.
          navs: const [_classes],
          tabTitles: const [],
          currentIndex: 0,
          onBranch: (_) {},
          go: (_, {bool push = true}) {},
          setupOpen: true,
          openToPay: () {},
          openBankStatements: () {},
        );
        final administration = [
          ...entries.setupGuide(),
          ...entries.administration(),
        ];
        final reporting = entries.reporting(
          sections: const ['finance', 'documents', 'analytics', 'templates'],
          onSection: (_) => false,
          comparesSites: true,
        );
        menu = (
          groups: navGroupsOf(
            entries,
            administration: administration,
            reporting: reporting,
          ),
          offered: {
            for (final e in [
              ...entries.money(),
              ...entries.salesPages(),
              ...entries.stockPages(),
              ...entries.sessionPages(),
              ...entries.cashPages(),
              ...entries.accounting(),
              ...administration,
              ...reporting,
              // #4836 -- where the studio shows, the classes to book are its page.
              if (studioPagesShown(entries.features, entries.permissions))
                ...entries.navTableEntries(),
            ])
              e.key,
          },
        );
        return const SizedBox();
      },
    ),
  );
  return menu;
}

/// An entry's key as the target tree writes it: without `drawer-`.
List<String> _keys(Iterable<DrawerEntry> entries) => [
  for (final e in entries) e.key.replaceFirst('drawer-', ''),
];

/// The tree: a group that lists its entries directly is a list, one with
/// folds a map from its own id (its daily pages) and each fold's id to their
/// entries.
Map<String, Object> _tree(List<NavGroup> groups) => {
  for (final g in groups)
    if (!g.isEmpty)
      g.id: g.sub.isEmpty
          ? _keys(g.entries)
          : {
              if (g.entries.isNotEmpty) g.id: _keys(g.entries),
              for (final level in g.sub) level.id: _keys(level.entries),
            },
};

/// The rules every group keeps, whoever the person is.
List<String> _brokenRules(_Menu menu) {
  final problems = <String>[];
  final placed = <String>[];
  for (final g in menu.groups) {
    placed.addAll(g.everyEntry.map((e) => e.key));
    if (g.icon == null) problems.add('${g.id}: a group has an icon');
    if (g.sub.length == 1 && g.entries.isEmpty) {
      problems.add('${g.id}: one fold that holds everything');
    }
    final order = [
      for (final level in ['reports', 'setup'])
        if (g.sub.any((s) => s.id == '${g.id}-$level')) '${g.id}-$level',
    ];
    if (order.join(' ') != g.sub.map((s) => s.id).join(' ')) {
      problems.add('${g.id}: levels ${g.sub.map((s) => s.id)}');
    }
    for (final level in g.sub) {
      if (level.isEmpty) problems.add('${level.id}: an empty level');
      if (level.icon != null) problems.add('${level.id}: a level has an icon');
      if (level.sub.isNotEmpty) problems.add('${level.id}: a third level');
    }
  }
  final twice = {
    for (final key in placed)
      if (placed.where((k) => k == key).length > 1) key,
  };
  if (twice.isNotEmpty) problems.add('placed twice: $twice');
  final lost = menu.offered.difference(placed.toSet());
  if (lost.isNotEmpty) problems.add('offered but in no group: $lost');
  final invented = placed.toSet().difference(menu.offered);
  if (invented.isNotEmpty) problems.add('in a group, not offered: $invented');
  return problems;
}

// The page shown, as the menu marks it (#4836): its one owning entry.
const NavActive _reserve = (
  entry: 'drawer-reserve',
  place: 'drawer-reserve',
  shortcut: true,
);
const NavActive _paymentMethods = (
  entry: 'drawer-payment-methods',
  place: 'drawer-payment-methods',
  shortcut: false,
);
const NavActive _quotes = (
  entry: 'drawer-quotes',
  place: 'drawer-quotes',
  shortcut: false,
);
// #4836 -- the till opened as a main activity: its group lists it too, and is
// left as the person left it.
const NavActive _till = (
  entry: 'drawer-till',
  place: 'drawer-till',
  shortcut: true,
);

void main() {
  testWidgets('with every feature and every right the desk shows the target '
      'tree', (tester) async {
    final menu = await _menu(tester, desk: true);
    expect(_tree(menu.groups), menuTargetTree(desk: true));
    expect(_brokenRules(menu), isEmpty);
  });

  testWidgets('a phone keeps the cash page in place of its desk doors, and '
      'nothing else differs', (tester) async {
    final phone = await _menu(tester, desk: false);
    final tree = _tree(phone.groups);
    expect(tree, menuTargetTree(desk: false));
    expect(
      {...tree}..remove('finance'),
      {...menuTargetTree(desk: true)}..remove('finance'),
    );
    expect((tree['finance']! as Map)['finance'], [
      'cash',
      'accounting',
      'vat-declarations',
    ]);
    expect(_brokenRules(phone), isEmpty);
  });

  testWidgets('every entry of the one-level menu is placed exactly once', (
    tester,
  ) async {
    final desk = await _menu(tester, desk: true);
    final phone = await _menu(tester, desk: false);
    List<String> placed(_Menu m) => [
      for (final g in m.groups) ...g.everyEntry.map((e) => e.key),
    ];
    for (final keys in [placed(desk), placed(phone)]) {
      expect(keys.toSet(), hasLength(keys.length), reason: 'a key twice');
      expect(_keysBefore, containsAll(keys), reason: 'an entry was added');
    }
    expect(
      {...placed(desk), ...placed(phone)},
      _keysBefore,
      reason: 'an entry of the one-level menu is gone; a main activity is '
          'in its group too (#4836)',
    );
  });

  testWidgets('a group lists its daily pages directly, then Reports and '
      'Setup as folds; the page shown opens its group and its fold, a main '
      'activity\'s page leaves its group as it was', (tester) async {
    final menu = await _menu(tester, desk: true);
    final sales = menu.groups.firstWhere((g) => g.id == 'sales');
    expect(_keys(sales.entries).first, 'quotes');
    expect(sales.entries.map((e) => e.key), contains('drawer-till'));
    expect(sales.sub.map((s) => s.title), ['Reports', 'Setup']);
    expect(sales.opensAt(_reserve), isFalse);
    expect(sales.opensAt(_quotes), isTrue);
    final setup = sales.sub.last;
    expect(setup.opensAt(_quotes), isFalse);
    expect(setup.opensAt(_reserve), isFalse);
    // The page a person is on opens its group and its fold.
    expect(sales.opensAt(_paymentMethods), isTrue);
    expect(setup.opensAt(_paymentMethods), isTrue);
    expect(sales.sub.first.opensAt(_paymentMethods), isFalse);
    // The till is in its group, which does not open for it.
    expect(sales.holds(_till), isTrue);
    expect(sales.opensAt(_till), isFalse);
  });

  group('a fold that holds nothing for a person is absent, and a group '
      'left with one kind of page lists its entries directly', () {
    for (final (name, rights, group, shape)
        in <(String, Set<WorkspacePermission>, String, Object?)>[
          (
            'who manages members and roles: the members, the roles in Setup',
            {
              WorkspacePermission.manageMembers,
              WorkspacePermission.manageRoles,
            },
            'people',
            {
              'people': ['members'],
              'people-setup': ['roles'],
            },
          ),
          (
            'who manages members only: one list',
            {WorkspacePermission.manageMembers},
            'people',
            ['members'],
          ),
          (
            'who sees the pay only: the employees, without the members',
            {WorkspacePermission.viewPay},
            'people',
            ['employees'],
          ),
          (
            'who configures payments only: the setup entries, directly',
            {WorkspacePermission.manageIntegrations},
            'sales',
            ['payment-methods', 'payment-config'],
          ),
          (
            'who reads the stock: no stock value among the reports, no settings',
            {WorkspacePermission.viewStock},
            'stock',
            {
              'stock': [
                'stock',
                'stock-transfers',
                'stock-counts',
                'stock-reorder',
                'stock-items',
              ],
              'stock-reports': ['stock-expiry'],
              'stock-setup': ['stock-places', 'stock-units', 'stock-groups'],
            },
          ),
          (
            'who configures only: the stock settings, directly',
            {WorkspacePermission.manageConfiguration},
            'stock',
            ['stock-settings'],
          ),
          (
            'who manages billing: no report in cash and accounting',
            {WorkspacePermission.manageBilling},
            'finance',
            // The bank statements: this table is given their sheet for everyone. #4655 -- the VAT declarations are
            // the owner's and the finance readers', not billing's.
            {
              'finance': [
                'bank-statements',
                'accounting',
              ],
              'finance-setup': ['vat', 'book-chart'], // #4645 the chart reads with billing (0338)
            },
          ),
          (
            'who only books: no sales group at all',
            {WorkspacePermission.makeReservations},
            'sales',
            null,
          ),
        ]) {
      testWidgets(name, (tester) async {
        final menu = await _menu(tester, permissions: rights, desk: true);
        expect(_tree(menu.groups)[group], shape);
        expect(_brokenRules(menu), isEmpty);
      });
    }
  });

  testWidgets('whatever the rights and the features, on a phone and at the '
      'desk: no empty fold, never one alone, every offered entry once', (
    tester,
  ) async {
    final people = <Set<WorkspacePermission>>[
      const {},
      _everyRight,
      for (final p in WorkspacePermission.values) {p},
      for (final p in WorkspacePermission.values) {..._everyRight}..remove(p),
    ];
    final businesses = <Set<WorkspaceFeature>>[
      _everyFeature,
      const {},
      for (final f in const [
        WorkspaceFeature.placeBooking,
        WorkspaceFeature.invoicing,
        WorkspaceFeature.moneyTab,
        WorkspaceFeature.stockManagement,
        WorkspaceFeature.purchases,
        WorkspaceFeature.vatManagement,
        WorkspaceFeature.roleManagement,
      ])
        {..._everyFeature}..remove(f),
    ];
    for (final desk in [true, false]) {
      for (final rights in people) {
        final menu = await _menu(tester, permissions: rights, desk: desk);
        expect(
          _brokenRules(menu),
          isEmpty,
          reason: 'desk=$desk, rights=${rights.map((p) => p.name)}',
        );
      }
      for (final features in businesses) {
        final menu = await _menu(tester, features: features, desk: desk);
        expect(
          _brokenRules(menu),
          isEmpty,
          reason:
              'desk=$desk, off='
              '${_everyFeature.difference(features).map((f) => f.name)}',
        );
      }
    }
  });
}
