// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody whose start page is My settings (one special right, no Overview) reaches the menu from there on a phone;
// whoever comes to My settings from another page has the way back and no second menu.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/main_activities.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';

const _menu = ValueKey('settings-menu-button');
const _drawer = ValueKey('shell-drawer');

/// The app at 390 px for a member holding [rights], in a business that keeps a stock and has no Overview.
Future<GoRouter> _pump(WidgetTester tester, List<WorkspacePermission> rights, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: const {'workspaceOverview': false, 'stockManagement': true},
  );
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    rolePermissions: {
      'member': [for (final p in rights) p.wireName],
    },
  );
  workspace.myMember = workspace.myMember.copyWith(isOwner: false, isAdmin: false);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return GoRouter.of(tester.element(find.byType(Scaffold).first));
}

void main() {
  test('who may only issue invoices starts on the money page of the shell, which has the menu', () {
    expect(
      startPageFor(
        const {WorkspaceFeature.moneyTab, WorkspaceFeature.invoicing},
        const {WorkspacePermission.issueInvoices},
      ),
      '/money',
    );
  });

  testWidgets('who may only manage the stock opens the menu from My settings and gets to it', (tester) async {
    final router = await _pump(tester, const [WorkspacePermission.manageStock]);
    expect(router.state.uri.path, '/settings', reason: 'their start page');
    await tester.tap(find.byKey(_menu));
    await tester.pumpAndSettle();
    expect(find.byKey(_drawer), findsOneWidget);
    await openMenuGroup(tester, 'stock');
    await tester.tap(find.byKey(const ValueKey('drawer-stock')));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/stock');
  });

  testWidgets('from another page My settings has its way back and no menu, also for them', (tester) async {
    final router = await _pump(tester, const [WorkspacePermission.manageStock]);
    router.go('/stock');
    await tester.pumpAndSettle();
    unawaited(router.push('/settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(_menu), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('a person with everyday rights sees the way back and no menu', (tester) async {
    final router = await _pump(tester, const [
      WorkspacePermission.useMessages,
      WorkspacePermission.makeReservations,
      WorkspacePermission.viewCalendar,
    ]);
    expect(router.state.uri.path, isNot('/settings'));
    unawaited(router.push('/settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(_menu), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('at the desk nothing is added: the sidebar is the menu', (tester) async {
    final router = await _pump(tester, const [WorkspacePermission.manageStock], size: const Size(1440, 900));
    expect(router.state.uri.path, '/settings');
    expect(find.byKey(_menu), findsNothing);
  });
}
