// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two levels of the business menu read as two levels in every language
// at enlarged text: in the drawer of a phone (390) and in the sidebar of a
// wide window (1440), at a text scale of 1.3, with every group and every
// fold (Reports, Setup) open, nothing overflows and no heading of a fold is cut. A
// group's own title is never cut either: it wraps onto a second line
// (#4836). A level's heading has no icon, starts where its group's title
// starts, and is drawn smaller and quieter than it. Measured in the app's
// own font: the test font's letters are squares.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/app/shell/shell_drawer_tiles.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

const _languages = ['en', 'fr', 'de', 'es', 'it'];

/// The app for an owner of a business with every feature, in [language], at
/// [size] and at a text scale of 1.3.
Future<void> _pump(WidgetTester tester, Size size, String language) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
        webShellProvider.overrideWithValue(true),
        localeStoreProvider.overrideWithValue(
          InMemoryLocaleStore()..languageCode = language,
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// The heading of the group or level [id]: its title's text.
Finder _heading(WidgetTester tester, String id) => find
    .descendant(
      of: menuGroup(id),
      matching: find.text(tester.widget<DrawerGroup>(menuGroup(id)).title),
    )
    .first;

/// The headings of modules and second levels that are cut, each measured
/// while its module is open (one module is open at a time, #4836); at least
/// one level per language is measured.
Future<List<String>> _cutHeadings(WidgetTester tester) async {
  final groups = [
    for (final g in tester.widgetList<DrawerGroup>(find.byType(DrawerGroup)))
      if (g.icon != null && (g.entries.isNotEmpty || g.after.isNotEmpty)) g.id,
  ];
  // #4836: a module's title wraps where it does not fit; it is never cut.
  expect(groups, hasLength(greaterThanOrEqualTo(8)));
  final cut = <String>[];
  var levels = 0;
  for (final id in groups) {
    await openMenuGroupWhole(tester, id);
    await tester.pumpAndSettle();
    final inside = menuLevelsOf(tester, id);
    levels += inside.length;
    for (final heading in [id, ...inside]) {
      final title = tester.renderObject<RenderParagraph>(
        _heading(tester, heading),
      );
      // A module's title wraps (no line limit); a level's keeps one line.
      final wraps = heading == id;
      if (title.didExceedMaxLines || (wraps && title.maxLines != null)) {
        cut.add('$heading: ${tester.widget<DrawerGroup>(menuGroup(heading)).title}');
      }
    }
  }
  // #4836: no Operations; the folds are Reports and Setup (stock, sales, finance: both; people, studio: setup).
  expect(levels, 8, reason: 'every fold of the menu is drawn');
  return cut;
}

void main() {
  setUpAll(loadRealFonts);

  for (final language in _languages) {
    testWidgets('$language at 390, text 1.3: the drawer with every level '
        'open cuts no level heading and overflows nowhere', (tester) async {
      await _pump(tester, const Size(390, 844), language);
      tester
          .firstState<ScaffoldState>(
            find.byWidgetPredicate((w) => w is Scaffold && w.drawer != null),
          )
          .openDrawer();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shell-drawer')), findsOneWidget);
      expect(await _cutHeadings(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$language at 1440, text 1.3: the sidebar with every level '
        'open cuts no level heading and overflows nowhere', (tester) async {
      await _pump(tester, const Size(1440, 900), language);
      expect(find.byKey(const ValueKey('shell-sidebar')), findsOneWidget);
      expect(await _cutHeadings(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a level\'s heading is quieter than its group\'s: no icon, the '
      'column of the group\'s title, a smaller and dimmer text', (
    tester,
  ) async {
    await _pump(tester, const Size(1440, 900), 'en');
    await openMenuGroup(tester, 'sales');
    await tester.pumpAndSettle();
    final group = _heading(tester, 'sales');
    final level = _heading(tester, 'sales-setup');
    expect(
      tester.getTopLeft(level).dx,
      tester.getTopLeft(group).dx,
      reason: 'a level starts where its group\'s title starts',
    );
    Finder icons(String id) => find.descendant(
      of: find
          .ancestor(of: _heading(tester, id), matching: find.byType(ListTile))
          .first,
      matching: find.byType(Icon),
    );
    // A group: its own icon and the chevron. A level: the chevron only.
    expect(icons('sales'), findsNWidgets(2));
    expect(icons('sales-setup'), findsOneWidget);
    TextStyle style(Finder heading) =>
        tester.renderObject<RenderParagraph>(heading).text.style!;
    expect(style(level).fontSize, lessThan(style(group).fontSize!));
    final scheme = Theme.of(tester.element(level)).colorScheme;
    expect(style(level).color, scheme.onSurfaceVariant);
    expect(style(group).color, isNot(scheme.onSurfaceVariant));
    // Still a target of full height for a finger.
    final tile = find
        .ancestor(of: level, matching: find.byType(ListTile))
        .first;
    expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
  });
}
