// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4836 — the menu shows its levels, one active page and the business it
// belongs to, in the desk's sidebar (272 px at 1440) and the phone's drawer
// (390): a group's daily pages start in its title's column with no icon, a
// page of a fold (Reports, Setup) one step further; no Operations is drawn;
// the first level is in named parts (Manage, This space); a group lists a
// main activity's page too, and the route-ownership map (#4821) highlights
// exactly one row; the business's name and the way back to Me stay on screen
// while the list scrolls.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_ownership.dart' show currentRouteOf;
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/shell/desk_breadcrumb.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/app/shell/shell_drawer_tiles.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/site_figures_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();

const _phone = Size(390, 844);
const _sidebar = Size(1440, 900);

Finder _key(String k) => find.byKey(ValueKey(k));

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
        localeStoreProvider.overrideWithValue(
          InMemoryLocaleStore()..languageCode = 'en',
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(DeskiloApp)),
  ).read(routerProvider);
}

/// Fixed frames: a page beside the menu may animate without end.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

Future<void> _go(WidgetTester tester, GoRouter router, String location) async {
  router.go(location);
  await _settle(tester);
  await _settle(tester);
}

/// The phone's drawer, opened from the bar.
Future<void> _openDrawer(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
  expect(_key('shell-drawer'), findsOneWidget);
}

double _start(WidgetTester tester, Finder f) => tester.getTopLeft(f).dx;

/// The text [text] drawn by the group or level [id] itself.
Finder _titleOf(String id, String text) =>
    find.descendant(of: menuGroup(id), matching: find.text(text)).first;

/// The label of the entry [key].
Finder _labelOf(String key) =>
    find.descendant(of: _key(key), matching: find.byType(Text)).first;

/// Sales & collections open with its Setup: the levels drawn as the person
/// reads them.
void _expectLevels(WidgetTester tester, String rendering) {
  final group = _start(tester, _titleOf('sales', _en.uxNavSales));
  final setup = _start(tester, _titleOf('sales-setup', _en.navLevelSetup));
  final quotes = _start(tester, _labelOf('drawer-quotes'));
  final methods = _start(tester, _labelOf('drawer-payment-methods'));
  final firstLevel = _start(tester, _labelOf('drawer-reserve'));
  final reason = '$rendering: group $group, Setup $setup, Quotes $quotes, '
      'Payment methods $methods';
  // A daily page and a fold start in their group's title column, like a
  // first-level row's text; a page of a fold starts one step further.
  expect(quotes, group, reason: reason);
  expect(setup, group, reason: reason);
  expect(firstLevel, group, reason: reason);
  expect(methods, quotes + 16, reason: reason);
  expect(find.text(_en.uxReportsTitle), findsWidgets);
  expect(find.text('Operations'), findsNothing, reason: rendering);
  // Only the first level carries an icon.
  expect(
    find.descendant(of: _key('drawer-reserve'), matching: find.byType(Icon)),
    findsOneWidget,
  );
  for (final page in ['drawer-quotes', 'drawer-payment-methods']) {
    expect(
      find.descendant(of: _key(page), matching: find.byType(Icon)),
      findsNothing,
      reason: '$rendering: $page has no icon',
    );
  }
}

/// The rows of the menu [of] drawn highlighted, by key.
List<String> _highlighted(WidgetTester tester, Finder of) => [
  for (final tile in tester.widgetList<ListTile>(
    find.descendant(of: of, matching: find.byType(ListTile)),
  ))
    if (tile.selected)
      if (tile.key case ValueKey<String>(:final value)) value,
];

void main() {
  testWidgets('the sidebar at 272 px draws the levels by their indent: a '
      'page of a level starts right of its heading and its group\'s title', (
    tester,
  ) async {
    final router = await _pump(tester, _sidebar);
    await _go(tester, router, '/payment-methods');
    expect(tester.getSize(_key('shell-sidebar')).width, 272);
    _expectLevels(tester, 'sidebar');
    // A group with one level lists its pages under its title, no icon.
    await openMenuGroup(tester, 'purchases');
    expect(
      _start(tester, _labelOf('drawer-suppliers')),
      _start(tester, _titleOf('purchases', _en.navPurchasesGroup)),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the phone\'s drawer draws the same indent', (tester) async {
    await _pump(tester, _phone);
    await _openDrawer(tester);
    await openMenuGroup(tester, 'sales');
    await openMenuGroup(tester, 'sales-setup');
    await tester.pumpAndSettle();
    _expectLevels(tester, 'drawer');
    expect(tester.takeException(), isNull);
  });

  testWidgets('in every module the daily pages start in the title\'s column '
      'with no icon, the pages of a fold 16 px further', (tester) async {
    final router = await _pump(tester, _sidebar);
    await _go(tester, router, '/reserve');
    final tree = menuTargetTree(desk: true);
    expect(tree.keys, hasLength(8));
    for (final MapEntry(key: id, value: shape) in tree.entries) {
      await openMenuGroupWhole(tester, id);
      await _settle(tester);
      final title = tester.widget<DrawerGroup>(menuGroup(id)).title;
      final column = _start(tester, _titleOf(id, title));
      final levels = <String, Object?>{
        if (shape is Map) ...shape.cast<String, Object?>() else id: shape,
      };
      for (final MapEntry(key: level, value: keys) in levels.entries) {
        for (final key in keys as List) {
          final page = find
              .descendant(of: menuGroup(level), matching: _key('drawer-$key'))
              .first;
          final label = find
              .descendant(of: page, matching: find.byType(Text))
              .first;
          await tester.ensureVisible(label);
          expect(
            _start(tester, label),
            level == id ? column : column + 16,
            reason: '$id › $level › $key',
          );
          expect(
            tester.widget<ListTile>(page).leading,
            isNull,
            reason: '$key has no icon',
          );
        }
      }
    }
    expect(find.text('Operations'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the first level is in three parts: the activities with no '
      'label, Manage over the modules, This space over what belongs to the '
      'space', (tester) async {
    final router = await _pump(tester, _sidebar);
    await _go(tester, router, '/reserve');
    final manage = find.text(_en.billingCustomerManage.toUpperCase());
    final space = find.text(_en.navPartThisSpace.toUpperCase());
    expect(manage, findsOneWidget);
    expect(space, findsOneWidget);
    double top(Finder f) => tester.getTopLeft(f).dy;
    expect(top(manage), greaterThan(top(_key('drawer-reserve'))));
    expect(top(manage), lessThan(top(_titleOf('reporting', _en.uxNavReporting))));
    await tester.ensureVisible(space);
    await _settle(tester);
    expect(top(space), greaterThan(top(_titleOf('workspace', _en.uxNavWorkspace))));
    for (final key in ['drawer-task-wizard', 'drawer-documents', 'drawer-privacy', 'drawer-settings']) {
      expect(top(_key(key)), greaterThan(top(space)), reason: key);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a main activity\'s page is in its module too: one row is '
      'highlighted, the module\'s while it is open, else the first level\'s; '
      'the classes to book read Book a class beside the studio', (tester) async {
    final router = await _pump(tester, _sidebar);
    final sidebar = _key('shell-sidebar');
    expect(
      find.descendant(
        of: _key('drawer-nav-classes'),
        matching: find.text(_en.navBookClass),
      ),
      findsOneWidget,
    );
    for (final (location, entry, module, title, label) in [
      ('/till', 'drawer-till', 'sales', _en.uxNavSales, _en.tillTitle),
      (
        Routes.sessionTimetable,
        'drawer-session-timetable',
        'studio',
        _en.featureSessionsTitle,
        _en.sessionTimetableTitle,
      ),
    ]) {
      await _go(tester, router, location);
      expect(_highlighted(tester, sidebar), [entry], reason: location);
      expect(menuPlaceOf(tester, entry), isNull,
          reason: '$location: its module is left folded');
      await openMenuGroup(tester, module);
      await _settle(tester);
      expect(menuPlaceOf(tester, entry), module, reason: location);
      expect(_highlighted(tester, sidebar), [entry], reason: location);
      final highlighted = find.descendant(
        of: menuGroup(module),
        matching: find.byWidgetPredicate((w) => w is ListTile && w.selected),
      );
      expect(highlighted, findsOneWidget, reason: '$location: the module\'s row');
      final crumbs = tester.widget<DeskBreadcrumb>(find.byType(DeskBreadcrumb)).crumbs;
      expect([crumbs.first.label, crumbs.last.label], [title, label]);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('one highlighted row per route, the entry that owns it, in its '
      'open group; the breadcrumb ends with its label', (tester) async {
    final router = await _pump(tester, _sidebar);
    final sidebar = _key('shell-sidebar');
    for (final (location, owner) in [
      ('/reserve', 'drawer-reserve'),
      ('/money/quotes', 'drawer-quotes'),
      ('/payment-methods', 'drawer-payment-methods'),
      ('/invoice-register', 'drawer-invoice-register'),
      ('/calendar?board=sessions', 'drawer-session-planner'),
      ('/calendar', 'drawer-tab-${ShellBranch.calendar}'),
      ('/sessions/roster', 'drawer-session-roster'),
      ('/stock/value', 'drawer-stock-value'),
      ('/members', 'drawer-members'),
      ('/sessions/held', 'drawer-nav-classes'),
      ('/till', 'drawer-till'),
    ]) {
      await _go(tester, router, location);
      expect(_highlighted(tester, sidebar), [owner], reason: location);
      if (location == '/sessions/held') continue; // a page with its own name
      final label = tester.widget<Text>(_labelOf(owner)).data;
      final crumbs = tester
          .widget<DeskBreadcrumb>(find.byType(DeskBreadcrumb))
          .crumbs;
      expect(crumbs.last.label, label, reason: location);
    }
    expect(tester.takeException(), isNull);
  });

  for (final (name, size) in [('sidebar', _sidebar), ('drawer', _phone)]) {
    testWidgets('the $name keeps the business and the way back to Me on '
        'screen while its long list scrolls', (tester) async {
      final router = await _pump(tester, size);
      if (size == _phone) {
        await _openDrawer(tester);
        await openMenuGroupWhole(tester, 'sales');
      } else {
        await _go(tester, router, '/payment-methods');
      }
      await tester.pumpAndSettle();
      final business = _key('drawer-workspace-name');
      final back = _key('drawer-back-to-me');
      final before = tester.getTopLeft(business);
      final firstRow = tester.getTopLeft(_key('drawer-reserve'));
      final list = find
          .ancestor(of: _key('drawer-reserve'), matching: find.byType(Scrollable))
          .first;
      await tester.drag(list, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(_key('drawer-reserve')).dy,
        lessThan(firstRow.dy),
        reason: 'the list scrolled',
      );
      expect(tester.getTopLeft(business), before);
      expect(tester.getTopLeft(business).dy, greaterThanOrEqualTo(0));
      expect(tester.getBottomLeft(back).dy, lessThanOrEqualTo(size.height));
      // Still a working way back, not covered by the list.
      await tester.tap(back);
      await _settle(tester);
      expect(currentRouteOf(router).path, Routes.me);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no chevron takes the primary colour; the open module is told '
      'by its bold title; Reports and Setup carry their count', (
    tester,
  ) async {
    final router = await _pump(tester, _sidebar);
    await _go(tester, router, '/payment-methods');
    final sidebar = _key('shell-sidebar');
    final scheme = Theme.of(tester.element(sidebar)).colorScheme;
    final folds = tester.widgetList<ExpansionTile>(
      find.descendant(of: sidebar, matching: find.byType(ExpansionTile)),
    );
    expect(folds, isNotEmpty);
    for (final fold in folds) {
      expect(fold.iconColor, scheme.onSurfaceVariant);
      expect(fold.collapsedIconColor, scheme.onSurfaceVariant);
      expect(fold.textColor, isNot(scheme.primary));
    }
    FontWeight? weight(String id, String title) => tester
        .renderObject<RenderParagraph>(_titleOf(id, title))
        .text
        .style
        ?.fontWeight;
    expect(weight('sales', _en.uxNavSales), FontWeight.w700);
    expect(weight('purchases', _en.navPurchasesGroup), isNot(FontWeight.w700));
    for (final level in ['sales-reports', 'sales-setup']) {
      await openMenuGroup(tester, level);
      await _settle(tester);
      final count = tester
          .widget<Text>(_key('drawer-level-count-$level'))
          .data;
      expect(count, '${menuEntriesOf(tester, level).length}', reason: level);
    }
    expect(_key('drawer-level-count-sales-operations'), findsNothing,
        reason: 'no Operations is drawn');
    expect(tester.takeException(), isNull);
  });

  testWidgets('one module open at a time; the module of the page on screen '
      'stays open', (tester) async {
    final router = await _pump(tester, _sidebar);
    await _go(tester, router, '/reserve');
    await openMenuGroup(tester, 'sales');
    await _settle(tester);
    expect(_key('drawer-quotes'), findsOneWidget);
    await openMenuGroup(tester, 'people');
    await _settle(tester);
    expect(_key('drawer-members'), findsOneWidget);
    expect(_key('drawer-quotes'), findsNothing, reason: 'Sales folded');

    await _go(tester, router, '/money/quotes');
    await openMenuGroup(tester, 'people');
    await _settle(tester);
    expect(_key('drawer-members'), findsOneWidget);
    expect(_key('drawer-quotes'), findsOneWidget,
        reason: 'the module of the page on screen stays open');
    expect(tester.takeException(), isNull);
  });
}
