// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The menu's entry for the members, in the drawer and in the permanent sidebar: it opens the first of the members' pages
// that the person may open and whose function is on, under that page's own title, and stands for nobody else. The settings
// carry the same entry.
import 'package:deskilo/app/members_entry.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _on = {WorkspaceFeature.memberDataExport, WorkspaceFeature.clientRecords};
const _entry = ValueKey('drawer-members');

/// Shows the menu of a person with [rights]; every page it opens says its own address.
Future<void> _menu(
  WidgetTester tester,
  Set<WorkspacePermission> rights, {
  required bool permanent,
  Set<WorkspaceFeature> features = _on,
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.myMember = workspace.myMember.copyWith(isOwner: false, isAdmin: false);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) {
          final menu = ShellDrawer(
            permanent: permanent,
            tabTitles: const [],
            visibleBranches: const [],
            currentIndex: 0,
            onBranch: (_) {},
            pendingEvents: 0,
          );
          return Scaffold(drawer: permanent ? null : menu, body: permanent ? SizedBox(width: 320, child: menu) : null);
        },
      ),
      for (final path in [Routes.members, Routes.membersPrivacy, Routes.membersRecordDisposal])
        GoRoute(path: path, builder: (context, state) => Text('at $path')),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: const Size(800, 2400),
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      enabledFeaturesSyncProvider.overrideWithValue(features),
      myPermissionsProvider.overrideWithValue(rights),
    ],
  );
  if (!permanent) tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
  await _frames(tester);
}

/// Enough frames for the menu or a page.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final en = AppLocalizationsEn();
  final cases = [
    ('managePrivacy', {WorkspacePermission.managePrivacy}, Routes.membersPrivacy, en.privacyAdminTitle),
    ('viewPersonalData', {WorkspacePermission.viewPersonalData}, Routes.membersPrivacy, en.privacyAdminTitle),
    ('administerClientRecords', {WorkspacePermission.administerClientRecords}, Routes.membersRecordDisposal, en.recordDisposalTitle),
    (
      'manageMembers beside another right',
      {WorkspacePermission.manageMembers, WorkspacePermission.administerClientRecords},
      Routes.members,
      en.membersTitle,
    ),
  ];
  for (final permanent in [false, true]) {
    for (final (name, rights, route, title) in cases) {
      testWidgets('$name opens $route, permanent: $permanent', (tester) async {
        await _menu(tester, rights, permanent: permanent);
        await openMenuGroup(tester, 'people');
        expect(find.descendant(of: find.byKey(_entry), matching: find.text(title)), findsOneWidget);
        await tester.tap(find.byKey(_entry));
        await _frames(tester);
        expect(find.text('at $route'), findsOneWidget);
      });
    }

    testWidgets('with the client records off their administrator has no entry, permanent: $permanent', (tester) async {
      await _menu(tester, {WorkspacePermission.administerClientRecords},
          permanent: permanent, features: {WorkspaceFeature.memberDataExport});
      expect(find.byKey(_entry, skipOffstage: false), findsNothing);
    });
  }

  test('the settings ask the same question as the menu, and nobody without a right gets an answer', () {
    for (final (_, rights, route, title) in cases) {
      expect(membersEntry(en, _on, rights), (route: route, title: title));
    }
    expect(membersEntry(en, _on, const {}), isNull);
    expect(membersEntry(en, const {}, {WorkspacePermission.managePrivacy}), isNull);
  });
}
