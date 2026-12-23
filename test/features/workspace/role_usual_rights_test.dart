// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Switching one right of a role leaves its other rights as they are, also
// when nothing was stored for the role before: the switch starts from the
// role's usual rights. The app's list of them is the server's.
import 'dart:io';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// A workspace that has nothing stored for any role, managed by its owner.
FakeWorkspaceRepository _newBusiness() {
  final repo = FakeWorkspaceRepository.withWorkspace();
  repo.workspaces[0] =
      repo.workspaces[0].copyWith(rolePermissions: const {});
  return repo;
}

/// The names a SQL function quotes in its body, as its snapshot has it.
Set<String> _quotedIn(String function, {String from = '', String to = ''}) {
  final sql =
      File('supabase/schema/functions/$function.sql').readAsStringSync();
  final body = sql.substring(sql.indexOf(r'AS $function$'));
  final start = from.isEmpty ? 0 : body.indexOf(from) + from.length;
  final end = to.isEmpty ? body.length : body.indexOf(to, start);
  return {
    for (final m in RegExp(r"'(\w+)'").allMatches(body.substring(start, end)))
      m.group(1)!,
  };
}

void main() {
  group('the first switch of a role starts from its usual rights', () {
    for (final role in [PermissionRole.admin, PermissionRole.coOwner]) {
      test('${role.wireName}: one right taken away, the others stay', () async {
        final repo = _newBusiness();
        final before = permissionsForRole(role, repo.workspaces.single);
        await repo.setRolePermission(repo.workspaces.single.id, role.wireName,
            WorkspacePermission.manageServices.wireName, enabled: false);
        expect(permissionsForRole(role, repo.workspaces.single),
            {...before}..remove(WorkspacePermission.manageServices));
      });
    }

    test('admin: one right given, the others stay', () async {
      final repo = _newBusiness();
      await repo.setRolePermission(
          repo.workspaces.single.id, 'admin', 'viewStock', enabled: true);
      expect(permissionsForRole(PermissionRole.admin, repo.workspaces.single), {
        ...defaultPermissionsFor(PermissionRole.admin),
        WorkspacePermission.viewStock,
      });
    });

    test('member: holds the one right given and nothing else', () async {
      final repo = _newBusiness();
      await repo.setRolePermission(
          repo.workspaces.single.id, 'member', 'viewCalendar', enabled: true);
      expect(permissionsForRole(PermissionRole.member, repo.workspaces.single),
          {WorkspacePermission.viewCalendar});
    });

    test('a stored list, an empty one included, is what the switch changes',
        () async {
      final repo = _newBusiness();
      repo.workspaces[0] =
          repo.workspaces[0].copyWith(rolePermissions: const {'admin': <String>[]});
      await repo.setRolePermission(
          repo.workspaces.single.id, 'admin', 'viewStock', enabled: true);
      expect(permissionsForRole(PermissionRole.admin, repo.workspaces.single),
          {WorkspacePermission.viewStock});
    });
  });

  testWidgets('after one tap the page shows every other right unchanged',
      (tester) async {
    tester.view.physicalSize = const Size(800, 12000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(workspace: _newBusiness()),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/roles');
    await tester.pumpAndSettle();

    Finder box(PermissionRole role, WorkspacePermission p) =>
        find.byKey(ValueKey('perm-${role.wireName}-${p.wireName}'));
    Map<String, bool?> shown() => {
          for (final role in PermissionRole.values)
            for (final p in WorkspacePermission.values)
              '${role.wireName} ${p.wireName}':
                  tester.widget<CheckboxListTile>(box(role, p)).value,
        };

    final before = shown();
    for (final (role, p, on) in [
      (PermissionRole.admin, WorkspacePermission.viewStock, true),
      (PermissionRole.coOwner, WorkspacePermission.manageBilling, false),
    ]) {
      await tester.ensureVisible(box(role, p));
      await tester.pumpAndSettle();
      await tester.tap(box(role, p));
      await tester.pumpAndSettle();
      before['${role.wireName} ${p.wireName}'] = on;
      expect(shown(), before);
    }
  });

  group('the app and the server name the same usual rights', () {
    Set<String> app(PermissionRole role) =>
        {for (final p in defaultPermissionsFor(role)) p.wireName};

    test('admin', () {
      expect(
          _quotedIn('role_default_permissions',
              from: "when 'admin' then", to: ']'),
          app(PermissionRole.admin));
    });

    test('co_owner: the whole catalogue', () {
      expect(File('supabase/schema/functions/role_default_permissions.sql')
              .readAsStringSync(),
          contains("when 'co_owner' then public.role_permission_catalog()"));
      expect(_quotedIn('role_permission_catalog'), app(PermissionRole.coOwner));
    });

    test('member: none', () {
      expect(app(PermissionRole.member), isEmpty);
    });
  });
}
