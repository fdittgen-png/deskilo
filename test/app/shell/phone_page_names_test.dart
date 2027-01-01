// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The name in a page's bar, and the window's title with it, is the name of the
// menu entry that owns the page: in a phone's menu, in its bottom bar, and in
// the sidebar of the desk, which has entries a phone does not. The walk takes
// its pages from the menu itself, for each person and business below: an entry
// added to the menu is walked the day it is added, and a page whose bar says
// something else fails here with both names. Two entries that open one page are named below, with
// the one the page is called by; a page is never called by its branch.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/app/shell/shell_drawer_entry.dart';
import 'package:deskilo/app/shell/shell_drawer_tiles.dart';
import 'package:deskilo/app/shell/shell_screen.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/core/ui/kit/page_title.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

/// The entries that open no page: what they do lies over the page shown.
const _noPage = {
  'drawer-search', // the search
  'drawer-purchases-to-pay', // the sheet of what is still to pay
};

/// The entries that open a page of another entry, each with that entry: the page has one name, its owner's.
const _pageOf = {
  'drawer-accounting-export':
      'drawer-invoice-register', // the export is a part of the register
  'drawer-events':
      'drawer-nav-messages', // the events are listed among the alerts
};

/// The entries whose page opens a part of itself beside its list at the desk: the window then names that part.
const _stepBeside = {
  'drawer-setup-guide', // the steps of the setup
};

/// Whether the window is a desk: the menu stands beside the page.
bool _wide(WidgetTester tester) => tester.view.physicalSize.width >= 1280;

Future<GoRouter> _pump(
  WidgetTester tester, {
  Set<WorkspaceFeature> off = const {},
  Set<WorkspacePermission>? permissions,
  String language = 'en',
  Size size = const Size(390, 844),
  bool drawer = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final features = effectiveFeatures(
    WorkspaceFeature.values.toSet().difference(off),
  );
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {
      for (final f in WorkspaceFeature.values) f.name: !off.contains(f),
    },
  );
  if (permissions != null) {
    workspace.myMember = workspace.myMember.copyWith(
      isAdmin: false,
      isOwner: false,
    );
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        if (permissions != null)
          myPermissionsProvider.overrideWithValue(permissions),
        webShellProvider.overrideWithValue(drawer),
        localeStoreProvider.overrideWithValue(
          InMemoryLocaleStore()..languageCode = language,
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider);
}

/// Lets a page build: fixed frames, since some pages animate without end.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  while (tester.takeException() != null) {}
}

/// Every entry of the menu, read from the drawer the phone opens, or from the
/// desk's sidebar: its first level, then each module's pages and folds.
Future<Map<String, DrawerEntry>> _menu(WidgetTester tester) async {
  if (find.byType(ShellDrawer).evaluate().isEmpty) {
    tester
        .state<ScaffoldState>(
          find
              .descendant(
                of: find.byType(ShellScreen),
                matching: find.byType(Scaffold),
              )
              .first,
        )
        .openDrawer();
  }
  await _settle(tester);
  Finder drawn(Type type) => find.descendant(
    of: find.byType(ShellDrawer),
    matching: find.byType(type, skipOffstage: false),
  );
  return {
    for (final tile in tester.widgetList<DrawerTile>(drawn(DrawerTile)))
      tile.entry.key: tile.entry,
    for (final group in tester.widgetList<DrawerGroup>(drawn(DrawerGroup)))
      for (final e in group.group.everyEntry) e.key: e,
  };
}

/// The name the bar on top shows: the shell's, or the page's own.
String? _barName(WidgetTester tester) {
  final bars = find.byType(AppBar).evaluate();
  if (bars.isEmpty) return null;
  final bar = find.byWidget(bars.last.widget);
  final chip = find.descendant(of: bar, matching: _k('space-chip-page'));
  if (chip.evaluate().isNotEmpty) return tester.widget<Text>(chip).data;
  final title = find.descendant(of: bar, matching: find.byType(PageTitle));
  if (title.evaluate().isNotEmpty) return tester.widget<PageTitle>(title.first).text;
  return pageNameOf((bars.last.widget as AppBar).title);
}

/// Presses every destination of a phone's bottom bar, each from [home] since some open a page without the bar, and
/// returns those whose page says another name in its bar or in the window's title.
Future<List<String>> _misnamedInBottomBar(WidgetTester tester, GoRouter router, String home) async {
  final wrong = <String>[];
  Future<ShellBottomBar> bar() async {
    router.go(home);
    await _settle(tester);
    return tester.widget<ShellBottomBar>(find.byType(ShellBottomBar));
  }

  final names = [for (final d in (await bar()).destinations) d.label];
  expect(names.length, greaterThan(2));
  for (final (i, name) in names.indexed) {
    (await bar()).onDestinationSelected(i);
    await _settle(tester);
    final (shown, window) = (_barName(tester), _windowPlace(tester));
    if (shown != name || window != name) {
      wrong.add('the bottom bar says "$name", ${currentRouteOf(router)} says "$shown" and its window "$window"');
    }
  }
  return wrong;
}

/// The window's title without the business and the app: the place it names.
String _windowPlace(WidgetTester tester) =>
    tester.widget<Title>(_k('window-title')).title.split(' — ').first;

/// Follows every entry of the menu and returns those whose page says another
/// name in its bar or in the window's title.
Future<List<String>> _misnamed(
  WidgetTester tester,
  GoRouter router,
  String home,
) async {
  final wrong = <String>[];
  router.go(home);
  await _settle(tester);
  final keys = (await _menu(tester)).keys.toList();
  expect(keys, isNotEmpty);
  for (final key in keys) {
    if (_noPage.contains(key)) continue;
    router.go(home);
    await _settle(tester);
    final menu = await _menu(tester);
    final owner = menu[_pageOf[key] ?? key]!.label;
    menu[key]!.onTap();
    await _settle(tester);
    final (bar, window) = (_barName(tester), _windowPlace(tester));
    if (_stepBeside.contains(key) && _wide(tester)) continue;
    // at the desk the breadcrumb names the page, and most pages have no bar of their own
    if ((bar != owner && !(bar == null && _wide(tester))) || window != owner) {
      wrong.add(
        '$key: the menu says "$owner", ${currentRouteOf(router)} says "$bar" and its window "$window"',
      );
    }
  }
  return wrong;
}

void main() {
  final cases =
      <
        String,
        ({
          Set<WorkspaceFeature> off,
          Set<WorkspacePermission>? permissions,
          String language,
        })
      >{
        'the owner of a business with every function': (
          off: {},
          permissions: null,
          language: 'en',
        ),
        'the owner of a business without places, its messages on their own': (
          off: {WorkspaceFeature.placeBooking, WorkspaceFeature.calendarHub},
          permissions: null,
          language: 'de',
        ),
        'the owner of a studio': (
          off: {WorkspaceFeature.placeBooking},
          permissions: null,
          language: 'it',
        ),
        // who reads the customers' invoices and issues none
        'a bookkeeper': (
          off: {},
          permissions: {WorkspacePermission.viewFinances},
          language: 'fr',
        ),
        'a member': (
          off: {WorkspaceFeature.placeBooking},
          permissions: {
            WorkspacePermission.useMessages,
            WorkspacePermission.viewCalendar,
            WorkspacePermission.viewMyMoney,
          },
          language: 'es',
        ),
      };
  for (final MapEntry(key: who, value: c) in cases.entries) {
    testWidgets('$who, in ${c.language}', (tester) async {
      final router = await _pump(
        tester,
        off: c.off,
        permissions: c.permissions,
        language: c.language,
      );
      final wrong = await _misnamed(tester, router, '/workspace-overview');
      expect(wrong, isEmpty, reason: wrong.join('\n'));
    });
  }

  testWidgets('at the desk, where the menu has entries a phone does not', (tester) async {
    final router = await _pump(tester, size: const Size(1280, 900));
    final wrong = await _misnamed(tester, router, '/workspace-overview');
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  for (final (who, home, off, permissions) in [
    ('the owner of a studio', '/workspace-overview', {WorkspaceFeature.placeBooking}, null),
    (
      'a member of a studio',
      '/money',
      {WorkspaceFeature.placeBooking},
      {
        WorkspacePermission.makeReservations,
        WorkspacePermission.useMessages,
        WorkspacePermission.viewCalendar,
        WorkspacePermission.viewMyMoney,
      },
    ),
  ]) {
    testWidgets('in the bottom bar of a phone, for $who', (tester) async {
      final router = await _pump(tester, off: off, permissions: permissions, drawer: false);
      final wrong = await _misnamedInBottomBar(tester, router, home);
      expect(wrong, isEmpty, reason: wrong.join('\n'));
    });
  }

  testWidgets('a page the menu of this person has no entry for gives the window its own name', (tester) async {
    final router = await _pump(tester, permissions: {WorkspacePermission.viewMyMoney});
    router.go('/invoices');
    await _settle(tester);
    expect(_barName(tester), 'My invoices');
    expect(_windowPlace(tester), 'My invoices');
  });
}
