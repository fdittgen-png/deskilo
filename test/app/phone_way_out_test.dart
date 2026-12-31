// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On a phone every page opened by a link or a reload, with nothing below it to
// go back to, shows a way out that works: the bar's menu of the tabs, or a back
// or a close of its own, which is pressed. The walk takes its pages from the table of routes, so a page added
// there is walked the day it is added; a page of one record is opened both with
// a record that is there, where the walk of the desk knows one, and with an
// address nobody has.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';
import '../ux/walked_routes.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

/// The addresses of the table of routes that show a page with chrome: not the one pinned screen, which is left by a
/// code. A part of an address that names a record is filled with one nobody has.
final List<String> _addresses = {
  for (final rule in routeRules)
    if (chromeOf(rule.pattern) != RouteChrome.kiosk)
      rule.pattern.replaceAll(RegExp(r':\w+'), 'nobody'),
  for (final (path, _, _, _) in deskWalkPages) path,
}.toList();

Future<GoRouter> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {
              for (final f in WorkspaceFeature.values) f.name: true,
            },
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(
          effectiveFeatures(WorkspaceFeature.values.toSet()),
        ),
        tillLayoutPortProvider.overrideWithValue(DemoTillLayouts()..seed()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider);
}

/// Opens [address] as a link does, in place of everything before.
Future<void> _open(WidgetTester tester, GoRouter router, String address) async {
  router.go(address);
  await _settled(tester);
}

/// Lets a page build: fixed frames, since some pages animate without end.
Future<void> _settled(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  while (tester.takeException() != null) {}
}

/// Leaves the page shown and says what is wrong with that, null when nothing is. It lies among the tabs of the business,
/// whose bar has the menu, or among those of Me, or it has a menu of its own; else its back or its close leads elsewhere.
Future<String?> _leave(WidgetTester tester, GoRouter router) async {
  final tabs = [
    _k('shell-title-bar'),
    _k('me-bar'),
    find.byTooltip('Open navigation menu'),
  ];
  if (tabs.any((way) => way.hitTestable().evaluate().isNotEmpty)) return null;
  final ways = [
    for (final name in ['Back', 'Close'])
      for (final button in find.byTooltip(name).hitTestable().evaluate())
        (name: name, button: button.widget),
  ];
  if (ways.isEmpty) return 'no way out';
  final page = currentRouteOf(router).path;
  final (:name, :button) = ways.first;
  await tester.tap(find.byWidget(button));
  await tester.pump();
  final failed = tester.takeException();
  await _settled(tester);
  if (failed != null) return 'its $name fails: $failed';
  return currentRouteOf(router).path == page ? 'its $name leads nowhere' : null;
}

void main() {
  for (var part = 0; part < 4; part++) {
    testWidgets(
      'every page opened by its address on a phone can be left (${part + 1} of 4)',
      (tester) async {
        final router = await _pump(tester);
        final stuck = <String>[];
        for (final (i, address) in _addresses.indexed) {
          if (i % 4 != part) continue;
          await _open(tester, router, address);
          final at = currentRouteOf(router);
          if (await _leave(tester, router) case final wrong?) {
            stuck.add('$address, at $at: $wrong');
          }
        }
        expect(stuck, isEmpty, reason: stuck.join('\n'));
      },
    );
  }

  testWidgets(
    'the roster opened by a link goes home, and one class of it to the roster',
    (tester) async {
      final router = await _pump(tester);
      await _open(tester, router, Routes.sessionRosterOf('demo-session-yoga'));
      await tester.tap(_k('page-back'));
      await _settled(tester);
      expect(currentRouteOf(router).path, Routes.sessionRoster);
      await tester.tap(_k('page-back'));
      await tester.pumpAndSettle();
      expect(_k('shell-title-bar').hitTestable(), findsOneWidget);
    },
  );
}
