// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4866 — a page closed to the person lands on their OWN start page (the
// first of their main activities, as their menu leads with it) and says why
// there: the role does not open it, or the business switched it off. The
// landing page then owns the title and the highlighted entry (#4821). Through
// the whole app at the desk (1440), as the owner's manual test did.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _notOpen = "This page isn't open to you.";
const _switchedOff = 'This function is switched off in this business.';

Finder _k(String key) => find.byKey(ValueKey(key));

/// A member who books, looks at the calendar, writes and pays: Bruno.
const _member = {
  WorkspacePermission.makeReservations,
  WorkspacePermission.viewCalendar,
  WorkspacePermission.useMessages,
  WorkspacePermission.viewMyMoney,
  WorkspacePermission.viewDirectory,
};

Future<GoRouter> _pump(
  WidgetTester tester, {
  bool admin = false,
  Set<WorkspacePermission>? permissions,
  Set<WorkspaceFeature> off = const {},
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final features = WorkspaceFeature.values.toSet().difference(off);
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {for (final f in WorkspaceFeature.values) f.name: !off.contains(f)},
  );
  if (admin) {
    workspace.myMember = workspace.myMember.copyWith(isAdmin: true, isOwner: false);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        if (permissions != null) myPermissionsProvider.overrideWithValue(permissions),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()..languageCode = 'en'),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }
  while (tester.takeException() != null) {}
}

Future<void> _open(WidgetTester tester, GoRouter router, String path) async {
  router.go(path);
  await _settle(tester);
}

String _windowTitle(WidgetTester tester) => tester.widget<Title>(_k('window-title')).title;

// test-inventory: structure is the invariant — the selected tiles of the desk's
// navigation are read from the widgets that draw them.
List<String> _selected(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(
    find.descendant(of: _k('desk-navigation'), matching: find.byType(ListTile)),
  ))
    if (tile.selected)
      if (tile.title case Text(:final data?)) data,
];

void main() {
  testWidgets('an administrator opening /billing lands on their start page, '
      'told the page is not open to them', (tester) async {
    final router = await _pump(tester, admin: true);
    await _open(tester, router, '/billing');
    // The administrator works as the owner does: the overview leads.
    expect(currentRouteOf(router).path, '/workspace-overview');
    expect(find.text(_notOpen), findsOneWidget);
    expect(_selected(tester), ['Overview']);
  });

  testWidgets('a member opening /roles lands on Reserve, told why, with the '
      "title and the highlight of Reserve", (tester) async {
    final router = await _pump(tester, permissions: _member);
    await _open(tester, router, '/money/sales');
    await _open(tester, router, '/roles');
    expect(currentRouteOf(router).path, '/reserve');
    expect(find.text(_notOpen), findsOneWidget);
    final selected = _selected(tester);
    expect(selected, hasLength(1));
    final reserve = tester.widget<ListTile>(
      find
          .descendant(
            of: find.descendant(of: _k('desk-navigation'), matching: _k('drawer-reserve')),
            matching: find.byType(ListTile),
            matchRoot: true,
          )
          .first,
    );
    expect(reserve.selected, isTrue, reason: 'Reserve is the highlighted row');
    expect(_windowTitle(tester), startsWith(selected.single));
  });

  testWidgets('a page whose function is switched off says so', (tester) async {
    final router = await _pump(
      tester,
      off: {WorkspaceFeature.roleManagement},
    );
    await _open(tester, router, '/roles');
    // The owner's start page: the overview.
    expect(currentRouteOf(router).path, '/workspace-overview');
    expect(find.text(_switchedOff), findsOneWidget);
    expect(find.text(_notOpen), findsNothing);
  });
}
