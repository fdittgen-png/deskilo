// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1528 — the roles a workspace defined, in memory.
//
// It refuses what 0247 refuses, because a fake that accepts a built-in
// key or a self-assignment lets a screen ship a Save the server rejects,
// with every screen test green.
import '../../../features/workspace/domain/workspace_permission.dart';
import '../../../features/workspace/domain/workspace_role.dart';
import '../../../features/workspace/domain/workspace_roles_repository.dart';
import '../../validation/pending_validation.dart';
import 'demo_role_changes.dart';

class FakeWorkspaceRoles implements WorkspaceRolesRepository {
  final roles = <WorkspaceRole>[];

  /// What the server does around a change of a role; the Demo wires it, a test that wires none keeps each change at once.
  DemoRoleChanges? changes;

  /// The rights the signed-in person may give, for a test that wires no [changes]; null gives them all.
  Set<WorkspacePermission>? mayGive;

  @override
  Future<Set<WorkspacePermission>> fetchRightsIMayGive(String workspaceId) async =>
      switch (changes) {
        final c? => c.mayGive(c.actor()),
        null => mayGive ?? WorkspacePermission.values.toSet(),
      };

  /// Keeps [role] in the place of the one with its key, or as a new one.
  void keep(WorkspaceRole role) {
    final at = roles.indexWhere((r) => r.key == role.key);
    if (at < 0) {
      roles.add(role);
    } else {
      roles[at] = role;
    }
  }

  /// #3293 — what the space's own active roles grant [memberId], as
  /// has_permission_raw adds them (whether they count is the customRoles
  /// switch, which effectivePermissions reads).
  Set<WorkspacePermission> grantedTo(String memberId) => {
        for (final role in roles)
          if (role.active &&
              !role.builtin &&
              (assignments[role.id] ?? const []).contains(memberId))
            ...role.permissions,
      };

  /// role id → member ids.
  final assignments = <String, List<String>>{};

  /// The member the caller is, so a self-assignment can be refused the
  /// way `assign_workspace_role` refuses it.
  String callerMemberId = 'member-1';

  @override
  Future<List<WorkspaceRole>> fetchRoles(String workspaceId) async =>
      List.of(roles);

  @override
  Future<List<String>> fetchRoleMembers(String roleId) async =>
      List.of(assignments[roleId] ?? const []);

  @override
  Future<Map<String, Set<String>>> fetchAssignments(String workspaceId) async {
    final out = <String, Set<String>>{};
    for (final entry in assignments.entries) {
      for (final memberId in entry.value) {
        (out[memberId] ??= <String>{}).add(entry.key);
      }
    }
    return out;
  }

  @override
  Future<String> setRole(String workspaceId, WorkspaceRole role) async {
    if (WorkspaceRole.builtInKeys.contains(role.key)) {
      throw StateError('the built-in roles are not redefined here');
    }
    final at = roles.indexWhere((r) => r.key == role.key);
    final id = at >= 0
        ? roles[at].id
        : (role.id.isEmpty ? 'role-${roles.length + 1}' : role.id);
    final stored = WorkspaceRole(
      id: id,
      key: role.key,
      names: role.names,
      permissions: role.permissions,
      sortOrder: role.sortOrder,
      active: role.active,
      builtin: at >= 0 && roles[at].builtin,
    );
    final before = at < 0 ? null : roles[at];
    try {
      changes?.ownRole(before, stored);
    } on PendingValidationException {
      // the rights wait; the name and the place of a known role are kept already
      if (before != null) {
        keep(WorkspaceRole(
          id: id,
          key: before.key,
          names: role.names,
          permissions: before.permissions,
          sortOrder: role.sortOrder,
          active: before.active,
          builtin: before.builtin,
        ));
      }
      rethrow;
    }
    keep(stored);
    return id;
  }

  @override
  Future<void> renameAdministrator(
    String workspaceId,
    Map<String, String> names,
  ) async {
    final at = roles.indexWhere((r) => r.builtin);
    if (at < 0) throw StateError('no built-in Administrator');
    final r = roles[at];
    roles[at] = WorkspaceRole(
      id: r.id,
      key: r.key,
      names: names,
      permissions: r.permissions,
      sortOrder: r.sortOrder,
      active: r.active,
      builtin: true,
    );
  }

  /// Invitation code → the role keys it carries (#2085).
  final invitationRoles = <String, List<String>>{};

  @override
  Future<void> setInvitationRoles(
    String workspaceId,
    String code,
    List<String> roleKeys,
  ) async {
    invitationRoles[code] = List.of(roleKeys);
  }

  @override
  Future<void> assignRole({
    required String memberId,
    required String roleId,
    required bool assign,
  }) async {
    if (memberId == callerMemberId) {
      throw StateError('a role is never assigned to yourself');
    }
    final held = assignments[roleId] ??= [];
    if (assign) {
      if (!held.contains(memberId)) held.add(memberId);
    } else {
      held.remove(memberId);
    }
  }
}
