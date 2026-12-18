// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4821 — one route-ownership map (lib/app/route_ownership.dart) gives every
// desk page its breadcrumb, its window title, its highlighted entry and its
// back: each read for the page the router shows now. One test per symptom the
// owner reported, through the whole app at 1440 in a business with every
// feature on (the Demo's reference space keeps them on).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/core/ui/kit/page_title.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

Future<GoRouter> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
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
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()..languageCode = 'en'),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider);
}

List<String> _crumbs(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: _k('desk-breadcrumb'), matching: find.byType(Text)),
  ))
    t.data!,
];

// test-inventory: structure is the invariant — the selected tiles of the desk's
// navigation and the back arrow of the page are read from the widgets that
// draw them.
String _windowTitle(WidgetTester tester) => tester.widget<Title>(_k('window-title')).title;

List<String> _selected(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(
    find.descendant(of: _k('desk-navigation'), matching: find.byType(ListTile)),
  ))
    if (tile.selected)
      if (tile.title case Text(:final data?)) data,
];

bool _back(WidgetTester tester) => find
    .descendant(of: _k('desk-page'), matching: find.byType(BackButtonIcon))
    .evaluate()
    .isNotEmpty;

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
  while (tester.takeException() != null) {}
}


/// Opens [key] from the desk's navigation, as a person does.
Future<void> _tap(WidgetTester tester, String key) async {
  final tile = find.descendant(of: _k('desk-navigation'), matching: _k(key));
  expect(tile, findsOneWidget, reason: 'the menu offers $key');
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await _settle(tester);
}

/// Builds every page title again, those of the pages under the top one
/// included: a page under another rebuilds whenever what it shows changes.
Future<void> _rebuildTitles(WidgetTester tester) async {
  for (final e in find.byType(PageTitle, skipOffstage: false).evaluate()) {
    e.markNeedsBuild();
  }
  await _settle(tester);
}

void main() {
  testWidgets('a page opened over a tab names itself, never the tab page '
      'under it (Stammdaten from Kurse)', (tester) async {
    final router = await _pump(tester);
    await _tap(tester, 'drawer-nav-classes');
    // #4836 — beside the studio's group the row says what it does, the page
    // is named as its row, and the breadcrumb is the studio's path.
    expect(_crumbs(tester), ['Classes and appointments', 'Book a class']);
    unawaited(router.push('/settings/master-data'));
    await _settle(tester);
    await _rebuildTitles(tester);
    expect(_crumbs(tester), isNot(contains('Classes')));
    expect(_crumbs(tester), isNot(contains('Book a class')));
    expect(_crumbs(tester).last, 'Master data');
    expect(_windowTitle(tester), startsWith('Master data'));
  });

  testWidgets('a tab names itself, never the tab shown before it',
      (tester) async {
    await _pump(tester);
    await _tap(tester, 'drawer-nav-classes');
    await _tap(tester, 'drawer-tab-${ShellBranch.directory}');
    await _rebuildTitles(tester);
    expect(_crumbs(tester), isNot(contains('Classes')));
    expect(_windowTitle(tester), isNot(startsWith('Classes')));
  });

  testWidgets('on Quotes the menu highlights Quotes alone, whatever was open '
      'before (Angebote after Mitglieder)', (tester) async {
    final router = await _pump(tester);
    await _tap(tester, 'drawer-tab-${ShellBranch.directory}');
    unawaited(router.push('/money/quotes'));
    await _settle(tester);
    await _rebuildTitles(tester);
    expect(_selected(tester), ['Quotes']);
    // A member opened from Quotes, and Back: Quotes again, Members no more.
    unawaited(router.push('/members'));
    await _settle(tester);
    expect(_selected(tester), ['Members & plans']);
    router.pop();
    await _settle(tester);
    expect(_selected(tester), ['Quotes']);
    expect(_crumbs(tester).last, 'Quotes');
  });

  testWidgets('an address the router redirects names the page it lands on '
      '(Kalender › Hinweise from /events)', (tester) async {
    final router = await _pump(tester);
    await _tap(tester, 'drawer-nav-classes');
    router.go('/events');
    await _settle(tester);
    await _settle(tester);
    expect(currentRouteOf(router).path, '/calendar');
    expect(_crumbs(tester), ['Calendar']);
    expect(_windowTitle(tester), startsWith('Calendar'));
    expect(_selected(tester), ['Calendar']);
  });

  testWidgets('a page the menu opens is a navigation root: no back arrow '
      '(Stundenplan, Kasse, Aufgaben-Assistent, as Überblick and Kalender)',
      (tester) async {
    await _pump(tester);
    for (final key in [
      'drawer-session-timetable',
      'drawer-till',
      'drawer-task-wizard',
      'drawer-nav-overview',
      'drawer-tab-${ShellBranch.calendar}',
    ]) {
      await _tap(tester, 'drawer-nav-classes');
      await _tap(tester, key);
      expect(_back(tester), isFalse, reason: '$key shows a back arrow');
    }
  });

  testWidgets('the same page reached from a task keeps its way back',
      (tester) async {
    final router = await _pump(tester);
    await _tap(tester, 'drawer-nav-overview');
    unawaited(router.push('/till'));
    await _settle(tester);
    expect(_back(tester), isTrue);
  });
}
