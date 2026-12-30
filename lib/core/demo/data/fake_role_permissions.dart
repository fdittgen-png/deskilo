// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2597 -- the in-memory half of RolePermissions: moved verbatim out of the part
// files; the state it reads is `FakeWorkspaceState`.
import 'dart:async';

import 'package:deskilo/features/workspace/domain/role_permission_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import 'demo_feature_gate.dart';
import 'demo_role_changes.dart';
import 'demo_workspace_domain.dart';
import 'fake_workspace_state.dart';

mixin FakeRolePermissions on FakeWorkspaceState
    implements RolePermissionRepository {
  /// What the server does around a change of a role's rights; the Demo wires it, a test that wires none keeps each change at once.
  DemoRoleChanges? roleChanges;

  /// The rights kept for [role] in [workspaceId], or its usual ones while nothing is kept.
  List<String> storedRights(String workspaceId, String role) {
    final kept = target(workspaceId)?.rolePermissions[role] as List<Object?>?;
    return [
      if (kept != null)
        for (final p in kept) '$p'
      else
        for (final r in PermissionRole.values)
          if (r.wireName == role)
            for (final p in defaultPermissionsFor(r)) p.wireName,
    ];
  }

  /// Keeps [rights] for [role] in [workspaceId].
  void keepRights(String workspaceId, String role, List<String> rights) {
    final i = workspaces.indexWhere((w) => w.id == workspaceId);
    if (i < 0) return;
    workspaces[i] = workspaces[i].copyWith(rolePermissions: {...workspaces[i].rolePermissions, role: rights});
  }

  @override
  Future<void> setRolePermissions(
    String workspaceId,
    String role,
    List<String> permissions,
  ) async {
    // #513 — mirrors set_role_permissions: caller must hold manageRoles.
    // #3293: in the workspace being edited — the Demo's spaces share one
    // list, whose first row is the main space.
    if (!effectivePermissions(
      myMember,
      target(workspaceId),
    ).contains(WorkspacePermission.manageRoles)) {
      throw const PostgrestException(
          message: 'only role managers may edit permissions', code: DkCode.dkn01);
    }
    demoRequireFeature(this, WorkspaceFeature.roleManagement, workspaceId: workspaceId);
    if (roleChanges case final changes? when changes.workspaceId == workspaceId) {
      changes.baseRole(role, now: storedRights(workspaceId, role), after: permissions);
    }
    keepRights(workspaceId, role, permissions);
  }

  /// Mirrors `set_role_permission`: one permission, merged into the list
  /// as it stands, or into the role's usual rights while nothing is stored
  /// for it. The role's other rights stay as they are.
  @override
  Future<void> setRolePermission(
    String workspaceId,
    String role,
    String permission, {
    required bool enabled,
  }) async {
    if (!effectivePermissions(
      myMember,
      target(workspaceId),
    ).contains(WorkspacePermission.manageRoles)) {
      throw const PostgrestException(
          message: 'only role managers may edit permissions', code: DkCode.dkn01);
    }
    demoRequireFeature(this, WorkspaceFeature.roleManagement, workspaceId: workspaceId);
    final now = storedRights(workspaceId, role);
    final next = [...now]..remove(permission);
    if (enabled) next.add(permission);
    next.sort();
    if (roleChanges case final changes? when changes.workspaceId == workspaceId) {
      changes.baseRole(role, now: now, after: next, permission: permission);
    }
    keepRights(workspaceId, role, next);
  }
}
