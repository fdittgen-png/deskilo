// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Default profile (#322): with several profiles the user checks ONE as
// the start-up default — the app opens on it at every start, while
// in-session switching still works and lasts until the next start.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

FakeWorkspaceRepository _twoWorkspaces() {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces.add(
    Workspace(
      id: 'ws-2',
      rolePermissions: everydayMatrix(),
      name: 'Second Space',
      countryCode: 'DE',
      currencyCode: 'EUR',
      timezone: 'Europe/Berlin',
      inviteCode: 'SECOND9999',
    ),
  );
  workspace.extraMyMemberships.add(
    const Member(
      id: 'member-b',
      workspaceId: 'ws-2',
      userId: 'user-1',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.active,
    ),
  );
  return workspace;
}

void main() {
  testWidgets(
      'checking the star sets the default; the star fills, radio '
      'semantics move it, re-tap clears it', (tester) async {
    final store = InMemoryDefaultWorkspaceStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(
          workspace: _twoWorkspaces(),
          defaultWorkspace: store,
        ), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/me/spaces/manage'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('profile-default-ws-2')));
    await tester.pumpAndSettle();
    expect(store.value, 'ws-2');

    // Radio semantics: checking the other moves the default.
    await tester.tap(find.byKey(const ValueKey('profile-default-ws-1')));
    await tester.pumpAndSettle();
    expect(store.value, 'ws-1');

    // Re-tapping the checked star clears it (back to last-active).
    await tester.tap(find.byKey(const ValueKey('profile-default-ws-1')));
    await tester.pumpAndSettle();
    expect(store.value, isNull);
  });

  testWidgets(
      'at start-up the checked default wins over the last active profile '
      '— and it is the SERVER value (#458), so a fresh install (empty '
      'local store) still lands on it', (tester) async {
    final active = InMemoryActiveWorkspaceStore()..value = 'ws-1';
    // Local store deliberately EMPTY: reinstall scenario. The server
    // knows the choice.
    final store = InMemoryDefaultWorkspaceStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(
          workspace: _twoWorkspaces()..serverDefaultWorkspaceId = 'ws-2',
          activeWorkspace: active,
          defaultWorkspace: store,
        ), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/me/spaces/manage'));
    await tester.pumpAndSettle();

    // The active check sits on the DEFAULT workspace, not the stored
    // last-active one.
    final row = find.ancestor(
      of: find.text('Second Space'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
    // The read wrote through to the offline cache.
    expect(store.value, 'ws-2');
  });

  testWidgets(
      'without a default the last active profile keeps winning (the #89 '
      'behavior)', (tester) async {
    final active = InMemoryActiveWorkspaceStore()..value = 'ws-2';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(
          // #1823 — no server default: the device's memory decides.
          workspace: _twoWorkspaces()..serverDefaultWorkspaceId = null,
          activeWorkspace: active,
        ), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/me/spaces/manage'));
    await tester.pumpAndSettle();

    final row = find.ancestor(
      of: find.text('Second Space'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
  });
}
