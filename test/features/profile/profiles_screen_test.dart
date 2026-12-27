// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Profiles: each membership with its role; switching persists across
// restarts; adding one leads to create or join.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/shell_bar.dart';
import '../../helpers/which_me.dart';
import '../me/me_app.dart' show tapIn;

Future<(FakeWorkspaceRepository, InMemoryActiveWorkspaceStore)> pumpProfiles(
  WidgetTester tester,
) async {
  final workspace = FakeWorkspaceRepository.withWorkspace()
    ..workspaces.add(
      const Workspace(
        id: 'ws-2',
        name: 'Beach Hub',
        countryCode: 'ES',
        currencyCode: 'EUR',
        timezone: 'Europe/Madrid',
        inviteCode: 'BEACHHUB1',
      ),
    )
    ..extraMyMemberships.add(
      const Member(
        id: 'member-9',
        workspaceId: 'ws-2',
        userId: 'user-1',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
      ),
    );
  final store = InMemoryActiveWorkspaceStore();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...standardTestOverrides(
        workspace: workspace,
        activeWorkspace: store,
      ), oldMe()],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tapShellBarControl(tester, 'shell-settings-button');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Back to Me'));
  await tester.pumpAndSettle();
  // The list is longer and lazy: scroll to the link, then tap it.
  await tapIn(tester, 'me-home-list', find.byKey(const ValueKey('me-home-manage')));
  return (workspace, store);
}

void main() {
  testWidgets('profiles list shows each membership with its role',
      (tester) async {
    await pumpProfiles(tester);

    expect(find.text('Test Space'), findsOneWidget);
    expect(find.text('Beach Hub'), findsOneWidget);
    expect(find.text('Owner'), findsOneWidget);
    expect(find.text('Member'), findsOneWidget);
    // First workspace is active by default.
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  testWidgets('tapping a profile switches and persists the active workspace',
      (tester) async {
    final (_, store) = await pumpProfiles(tester);

    await tester.tap(find.text('Beach Hub'));
    await tester.pumpAndSettle();

    expect(store.value, 'ws-2');
    // The check mark moved to the Beach Hub card.
    final checkFinder = find.descendant(
      of: find.widgetWithText(Card, 'Beach Hub'),
      matching: find.byIcon(Icons.check_circle),
    );
    expect(checkFinder, findsOneWidget);
  });

  testWidgets('standalone environments and default controls fit enlarged phone text', (tester) async {
    tester.view.physicalSize = const Size(320, 1100);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpProfiles(tester);
    // One of the two is a test and says so; the real one alone has no mark.
    expect(find.text('Test — for trying things out'), findsOneWidget);
    expect(find.textContaining('the invoices are owed'), findsNothing);
    expect(find.text('BEACHHUB1'), findsNothing);
    final button = find.byKey(const ValueKey('profile-default-ws-2'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.descendant(of: button, matching: find.byIcon(Icons.home_rounded)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a persisted choice survives a restart', (tester) async {
    final store = InMemoryActiveWorkspaceStore()..value = 'ws-2';
    // #1823 — no server default: the device's memory of this person decides.
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..serverDefaultWorkspaceId = null
      ..workspaces.add(
        const Workspace(
          id: 'ws-2',
          name: 'Beach Hub',
          countryCode: 'ES',
          currencyCode: 'EUR',
          timezone: 'Europe/Madrid',
          inviteCode: 'BEACHHUB1',
        ),
      )
      ..extraMyMemberships.add(
        const Member(
          id: 'member-9',
          workspaceId: 'ws-2',
          userId: 'user-1',
          isAdmin: false,
          isOwner: false,
          status: MemberStatus.active,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(
          workspace: workspace,
          activeWorkspace: store,
        ), oldMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Worker profile in ws-2 → no owner affordances on the Plan tab.
    expect(find.byIcon(Icons.design_services_outlined), findsNothing);
  });

  testWidgets('add-a-profile leads to the create/join screen',
      (tester) async {
    await pumpProfiles(tester);

    await tester.tap(find.text('Add a profile'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to DesKilo'), findsOneWidget);
  });
}
