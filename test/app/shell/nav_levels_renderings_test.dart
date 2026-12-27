// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The levels of the business menu through the app, in its three renderings:
// the drawer of a phone, the sidebar of a wide window and the flyout of the
// rail show one tree; a group lists its daily pages directly (#4836), and its
// folds (Reports, Setup) open when asked or when the page on screen is
// inside; Tab walks a group in reading order; the breadcrumb names the group,
// the fold and the page.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/shell/desk_breadcrumb.dart';
import 'package:deskilo/app/shell/desk_rail.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/site_figures_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();

const _phone = Size(390, 844);
const _rail = Size(1024, 768);
const _sidebar = Size(1440, 900);

Finder _key(String k) => find.byKey(ValueKey(k));

/// Scrolls the rail until [key] is built: the rail is a lazy list, and every feature on fills it past the window.
Future<void> _railShows(WidgetTester tester, String key) async {
  await tester.scrollUntilVisible(
    _key(key),
    100,
    scrollable: find.descendant(of: find.byType(DeskRail), matching: find.byType(Scrollable)).first,
  );
  await tester.pump();
}

/// The app for an owner of a business with every feature, at [size].
Future<GoRouter> _pump(WidgetTester tester, Size size) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final features = WorkspaceFeature.values.toSet();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {for (final f in features) f.name: true},
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        // the business has more than one site, so the menu lists the page that compares them
        siteFiguresShownProvider.overrideWithValue(true),
        webShellProvider.overrideWithValue(true),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider);
}

Future<void> _go(WidgetTester tester, GoRouter router, String path) async {
  router.go(path);
  await tester.pumpAndSettle();
}

String _bare(String key) =>
    key.replaceFirst('rail-', '').replaceFirst('drawer-', '');

String? _name(Element e) => switch (e.widget.key) {
  ValueKey<String>(:final value) => value,
  _ => null,
};

/// What a group's open flyout holds, in reading order, in the shape of
/// [menuTargetTree]: its daily pages, and its folds by id. A fold drawn open
/// is a heading followed by its entries; one that opens when asked is a
/// submenu, opened here to be read.
Future<Object> _flyoutOf(WidgetTester tester, String group) async {
  await _railShows(tester, 'rail-group-$group');
  await tester.tap(_key('rail-group-$group'));
  await tester.pumpAndSettle();
  List<Element> items() => find
      .byWidgetPredicate(
        (w) =>
            w is MenuItemButton ||
            (w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'rail-group-$group-',
                )),
      )
      .evaluate()
      .toList();
  final direct = <String>[];
  final levels = <String, List<String>>{};
  final asked = <String>[];
  String? level;
  for (final e in items()) {
    final name = _name(e)!;
    if (e.widget is SubmenuButton) {
      asked.add(name);
      levels[name.replaceFirst('rail-group-', '')] = [];
      level = null;
    } else if (e.widget is MenuItemButton) {
      (level == null ? direct : levels[level]!).add(_bare(name));
    } else {
      level = name.replaceFirst('rail-group-', '');
      levels[level] = [];
    }
  }
  final shown = items().map(_name).toSet();
  for (final name in asked) {
    await tester.tap(_key(name));
    await tester.pumpAndSettle();
    levels[name.replaceFirst('rail-group-', '')] = [
      for (final e in items())
        if (e.widget is MenuItemButton && !shown.contains(_name(e)))
          _bare(_name(e)!),
    ];
    await tester.tap(_key(name));
    await tester.pumpAndSettle();
  }
  await tester.tap(_key('rail-group-$group'));
  await tester.pumpAndSettle();
  expect(find.byType(MenuItemButton), findsNothing, reason: 'flyout closed');
  return levels.isEmpty
      ? direct
      : {if (direct.isNotEmpty) group: direct, ...levels};
}

/// The control the keyboard is on: its nearest key.
String _stop() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null || !context.mounted) return '';
  var name = '';
  context.visitAncestorElements((e) {
    final key = e.widget.key;
    if (key is ValueKey<String>) {
      name = key.value;
      return false;
    }
    return true;
  });
  return name;
}

/// The stops Tab walks through until it is back where it started.
Future<List<String>> _tabStops(WidgetTester tester, {int limit = 200}) async {
  final stops = <String>[];
  FocusNode? first;
  for (var i = 0; i < limit; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final now = FocusManager.instance.primaryFocus;
    if (now == first) break;
    first ??= now;
    stops.add(_stop());
  }
  return stops;
}

List<String> _crumbs(WidgetTester tester) => [
  for (final c
      in tester.widget<DeskBreadcrumb>(find.byType(DeskBreadcrumb)).crumbs)
    c.label,
];

void main() {
  testWidgets('the drawer of a phone shows the tree, a group open on its '
      'daily pages', (tester) async {
    await _pump(tester, _phone);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(_key('shell-drawer'), findsOneWidget);

    await openMenuGroup(tester, 'sales');
    // Daily work is there at once; what is read or configured waits.
    expect(menuLevelsOf(tester, 'sales'), ['sales-reports', 'sales-setup']);
    expect(_key('drawer-quotes'), findsOneWidget);
    expect(_key('drawer-invoices'), findsOneWidget);
    expect(_key('drawer-billing-customers'), findsOneWidget);
    expect(_key('drawer-invoice-register'), findsNothing);
    expect(_key('drawer-payment-methods'), findsNothing);
    await openMenuGroup(tester, 'sales-setup');
    expect(_key('drawer-billing'), findsOneWidget);
    expect(_key('drawer-payment-methods'), findsOneWidget);

    expect(await menuTreeDrawn(tester), menuTargetTree(desk: false));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sidebar at 1440 and the rail\'s flyouts at 1024 show the '
      'same tree', (tester) async {
    final wide = await _pump(tester, _sidebar);
    await _go(tester, wide, '/reserve');
    expect(_key('shell-sidebar'), findsOneWidget);
    final sidebar = await menuTreeDrawn(tester);
    expect(sidebar, menuTargetTree(desk: true));

    await tester.pumpWidget(const SizedBox.shrink());
    final narrow = await _pump(tester, _rail);
    await _go(tester, narrow, '/reserve');
    expect(_key('desk-rail'), findsOneWidget);
    final flyouts = {
      for (final group in sidebar.keys) group: await _flyoutOf(tester, group),
    };
    expect(flyouts, sidebar);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in a flyout every level is there at once: the daily pages '
      'first, reports and setup as labels over their pages (#4836)', (tester) async {
    final router = await _pump(tester, _rail);
    await _go(tester, router, '/reserve');
    await _railShows(tester, 'rail-group-sales');
    await tester.tap(_key('rail-group-sales'));
    await tester.pumpAndSettle();
    expect(_key('rail-drawer-quotes'), findsOneWidget);
    expect(_key('rail-drawer-billing-customers'), findsOneWidget);
    expect(_key('rail-drawer-payment-methods'), findsOneWidget);
    expect(find.text(_en.uxReportsTitle), findsOneWidget);
    expect(find.text(_en.navLevelSetup), findsOneWidget);
    expect(_key('rail-group-sales-operations'), findsNothing);
    for (final level in ['sales-reports', 'sales-setup']) {
      expect(
        tester.widget(_key('rail-group-$level')),
        isNot(isA<SubmenuButton>()),
        reason: '$level: a heading over its entries, not a control',
      );
    }
    expect(find.byType(SubmenuButton), findsNothing);
    await tester.ensureVisible(_key('rail-drawer-payment-methods'));
    await tester.pumpAndSettle();
    await tester.tap(_key('rail-drawer-payment-methods'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/payment-methods');
  });

  testWidgets('on a page inside Setup: the sidebar shows it selected with '
      'its level open, the flyout too', (tester) async {
    final wide = await _pump(tester, _sidebar);
    await _go(tester, wide, '/payment-methods');
    expect(menuLevelsOf(tester, 'sales'), ['sales-reports', 'sales-setup']);
    expect(
      tester.widget<ListTile>(_key('drawer-payment-methods')).selected,
      isTrue,
    );
    expect(_key('drawer-quotes'), findsOneWidget, reason: 'daily pages open');
    expect(_key('drawer-invoice-register'), findsNothing, reason: 'reports');
    // Another group stays folded.
    expect(_key('drawer-stock'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    final narrow = await _pump(tester, _rail);
    await _go(tester, narrow, '/payment-methods');
    await _railShows(tester, 'rail-group-sales');
    await tester.tap(_key('rail-group-sales'));
    await tester.pumpAndSettle();
    expect(
      tester.widget(_key('rail-group-sales-setup')),
      isNot(isA<SubmenuButton>()),
      reason: 'the level of the page on screen is drawn open',
    );
    final scheme = Theme.of(tester.element(_key('rail-drawer-payment-methods')))
        .colorScheme;
    Color? background(String key) => tester
        .widget<MenuItemButton>(_key(key))
        .style
        ?.backgroundColor
        ?.resolve(const {});
    expect(
      background('rail-drawer-payment-methods'),
      scheme.secondaryContainer,
    );
    expect(background('rail-drawer-billing'), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tab walks a group of the sidebar in reading order: the '
      'group, its daily pages, each fold, the entries of an open fold', (tester) async {
    final router = await _pump(tester, _sidebar);
    await _go(tester, router, '/payment-methods');
    final stops = await _tabStops(tester);
    final from = stops.indexOf('drawer-group-sales-true');
    final to = stops.indexOf('drawer-group-purchases-false');
    expect(from, isNonNegative, reason: '$stops');
    expect(to, greaterThan(from), reason: '$stops');
    final sales = menuTargetTree(desk: true)['sales']! as Map;
    expect(stops.sublist(from, to), [
      'drawer-group-sales-true',
      // #4836 — the daily pages follow the group directly.
      for (final key in sales['sales'] as List) 'drawer-$key',
      'drawer-group-sales-reports-false',
      'drawer-group-sales-setup-true',
      for (final key in sales['sales-setup'] as List) 'drawer-$key',
    ]);
  });

  testWidgets('Tab walks the drawer of a phone in the same order', (
    tester,
  ) async {
    await _pump(tester, _phone);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await openMenuGroup(tester, 'people');
    await tester.pumpAndSettle();
    final stops = await _tabStops(tester);
    final from = stops.indexOf('drawer-group-people-false');
    expect(from, isNonNegative, reason: '$stops');
    expect(stops.sublist(from, from + 4), [
      'drawer-group-people-false',
      'drawer-members',
      'drawer-employees',
      'drawer-group-people-setup-false',
    ]);
  });

  testWidgets('the breadcrumb names the group, the fold and the page; a '
      'daily page, and the page of a group that lists its entries directly, '
      'have no fold to name', (
    tester,
  ) async {
    final router = await _pump(tester, _sidebar);
    await _go(tester, router, '/payment-methods');
    expect(_crumbs(tester), [
      _en.uxNavSales,
      _en.navLevelSetup,
      _en.paymentInstructionsTitle,
    ]);
    await _go(tester, router, '/money/quotes');
    expect(_crumbs(tester), [_en.uxNavSales, _en.quotesTitle]);
    await _go(tester, router, '/stock/value');
    expect(_crumbs(tester), [
      _en.permModuleStock,
      _en.uxReportsTitle,
      _en.stockValueTitle,
    ]);
    await _go(tester, router, '/vat');
    expect(_crumbs(tester).take(3), [
      _en.uxNavFinance,
      _en.navLevelSetup,
      _en.vatTitle,
    ]);
    await _go(tester, router, '/money/suppliers');
    expect(_crumbs(tester), [_en.navPurchasesGroup, _en.bookRoleSuppliers]);
    await _go(tester, router, '/availability');
    expect(_crumbs(tester).take(2), [
      _en.uxNavWorkspace,
      _en.availabilityTitle,
    ]);
  });
}
