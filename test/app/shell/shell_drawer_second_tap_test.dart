// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A quick second tap in a business's menu: the drawer needs a moment to slide
// shut and its lines can still be reached meanwhile. Whatever the second tap
// hits, the person stays on a page they asked for. A finger holds the closing
// drawer where it touches it, a screen reader acts on a line without touching
// it: both are tried, at several moments.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_ownership.dart' show currentRouteOf;
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/app/shell/shell_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';

/// The widget with the value key [key].
Finder _key(String key) => find.byKey(ValueKey(key));

/// A business on a phone whose navigation is the menu, high enough that no
/// line of it has to be scrolled to.
Future<GoRouter> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: const {'purchases': true, 'quickSearch': true},
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        webShellProvider.overrideWithValue(true),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return GoRouter.of(tester.element(find.byType(ShellScreen)));
}

/// Opens the menu, and in it the [group] a line stands in.
Future<void> _openMenu(WidgetTester tester, {String? group}) async {
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
  if (group != null) await openMenuGroup(tester, group);
}

/// Acts on [line] as a finger does, or as a screen reader does ([spoken]):
/// without touching the menu, whatever lies over it.
Future<void> _act(WidgetTester tester, String line, {required bool spoken}) async {
  if (!spoken) {
    // the same spot both times: a finger does not follow the menu
    return tester.tapAt(Offset(60, tester.getCenter(_key(line)).dy));
  }
  final node = tester.getSemantics(_key(line));
  tester.semantics.tap(
    find.semantics.byPredicate((found) => found.id == node.id),
  );
}

/// Acts on [first], and on [second] [after] milliseconds later, while the menu
/// is still sliding shut (0: before the next frame); then all comes to rest.
Future<void> _twice(
  WidgetTester tester,
  String first,
  String second, {
  required bool spoken,
  required int after,
}) async {
  await _act(tester, first, spoken: spoken);
  if (after > 0) {
    await tester.pump();
    await tester.pump(Duration(milliseconds: after));
  }
  expect(
    tester.getRect(_key(second)).right,
    greaterThan(60),
    reason: 'the menu is still on its way, the line under the finger',
  );
  await _act(tester, second, spoken: spoken);
  await tester.pumpAndSettle();
}

/// No failure, the shell still there, no menu left open, and no step of Back
/// kept for a menu that is gone: Back would do nothing the first time.
void _expectShellStands(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  final shell = find.byType(ShellScreen, skipOffstage: false);
  expect(shell, findsOneWidget);
  expect(find.byType(ShellDrawer, skipOffstage: false), findsNothing);
  final frame = find
      .descendant(
        of: shell,
        matching: find.byType(Scaffold, skipOffstage: false),
        skipOffstage: false,
      )
      .first;
  expect(ModalRoute.of(tester.element(frame))!.willHandlePopInternally, isFalse);
}

void main() {
  for (final spoken in [false, true]) {
    final by = spoken ? 'by screen reader' : 'by finger';

    // The tabs leave the menu in reach until it is shut.
    for (final after in [0, 50, 90]) {
      final when = '$by, $after ms later';

      for (final (name, line, path) in const [
        ('a tab', 'drawer-tab-1', '/calendar'),
        ('Reserve', 'drawer-reserve', '/reserve'),
      ]) {
        testWidgets('a second tap on $name, $when, keeps its page', (tester) async {
          final semantics = tester.ensureSemantics();
          final router = await _pump(tester);
          await _openMenu(tester);
          await _twice(tester, line, line, spoken: spoken, after: after);
          _expectShellStands(tester);
          expect(currentRouteOf(router).path, path);
          semantics.dispose();
        });
      }

      for (final (name, second, path) in const [
        ('another tab', 'drawer-tab-2', '/directory'),
        ('a line that opens a page over the shell', 'drawer-settings', '/settings'),
      ]) {
        testWidgets('a tab, then $name, $when: the page of the second line '
            'stands', (tester) async {
          final semantics = tester.ensureSemantics();
          final router = await _pump(tester);
          await _openMenu(tester);
          await _twice(tester, 'drawer-tab-1', second, spoken: spoken, after: after);
          _expectShellStands(tester);
          expect(currentRouteOf(router).path, path);
          semantics.dispose();
        });
      }
    }

    // A page, a sheet or a dialog over the shell covers the menu from its
    // first frame on: only a second tap before that frame reaches a line.
    testWidgets('a second tap on a line that opens a page over the shell, $by, '
        'opens it once: one step back is the shell', (tester) async {
      final semantics = tester.ensureSemantics();
      final router = await _pump(tester);
      await _openMenu(tester);
      await _twice(tester, 'drawer-settings', 'drawer-settings', spoken: spoken, after: 0);
      _expectShellStands(tester);
      expect(currentRouteOf(router).path, '/settings');
      router.pop();
      await tester.pumpAndSettle();
      expect(currentRouteOf(router).path, '/reserve');
      semantics.dispose();
    });

    testWidgets('a line that opens a page over the shell, then a tab, $by: the '
        'page of the second line stands', (tester) async {
      final semantics = tester.ensureSemantics();
      final router = await _pump(tester);
      await _openMenu(tester);
      await _twice(tester, 'drawer-settings', 'drawer-tab-1', spoken: spoken, after: 0);
      _expectShellStands(tester);
      expect(currentRouteOf(router).path, '/calendar');
      semantics.dispose();
    });

    testWidgets('a second tap on Search, $by, opens search once over the page', (tester) async {
      final semantics = tester.ensureSemantics();
      final router = await _pump(tester);
      await _openMenu(tester);
      await _twice(tester, 'drawer-search', 'drawer-search', spoken: spoken, after: 0);
      _expectShellStands(tester);
      expect(currentRouteOf(router).path, '/reserve');
      expect(find.byType(Dialog), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a second tap on To pay, $by, opens its sheet once', (tester) async {
      final semantics = tester.ensureSemantics();
      final router = await _pump(tester);
      await _openMenu(tester, group: 'purchases');
      await _twice(tester, 'drawer-purchases-to-pay', 'drawer-purchases-to-pay', spoken: spoken, after: 0);
      _expectShellStands(tester);
      expect(currentRouteOf(router).path, '/reserve');
      expect(find.byType(BottomSheet), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a second tap on Back to Me, $by, keeps Me', (tester) async {
      final semantics = tester.ensureSemantics();
      final router = await _pump(tester);
      await _openMenu(tester);
      await _twice(tester, 'drawer-back-to-me', 'drawer-back-to-me', spoken: spoken, after: 0);
      expect(tester.takeException(), isNull);
      expect(currentRouteOf(router).path, '/me');
      expect(find.byType(ShellDrawer, skipOffstage: false), findsNothing);
      semantics.dispose();
    });
  }
}
