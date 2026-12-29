// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1528 — the roles of 0247, read through its select policies and
// written through its two definers.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/validation/pending_validation.dart';
import '../domain/workspace_permission.dart';
import '../domain/workspace_role.dart';
import '../domain/workspace_roles_repository.dart';

class SupabaseWorkspaceRoles implements WorkspaceRolesRepository {
  const SupabaseWorkspaceRoles(this._client);

  final SupabaseClient _client;

  @override
  Future<List<WorkspaceRole>> fetchRoles(String workspaceId) async {
    final rows = await fetchConfigurationList(table: 'workspace_roles', build: () => _client
        .from('workspace_roles')
        .select('id, key, permissions, names, sort_order, active, builtin')
        .eq('workspace_id', workspaceId)
        .order('id', ascending: true));
    return [
      for (final row in rows as List)
        () {
          final map = Map<String, dynamic>.from(row as Map);
          return WorkspaceRole(
            id: '${map['id']}',
            key: '${map['key']}',
            names: {
              for (final e in (map['names'] as Map? ?? const {}).entries)
                '${e.key}': '${e.value}',
            },
            permissions: {
              for (final name in (map['permissions'] as List? ?? const []))
                for (final p in WorkspacePermission.values)
                  // A permission this app does not know is a server newer
                  // than the app; the role renders with the rest.
                  if (p.wireName == '$name') p,
            },
            sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
            active: map['active'] as bool? ?? true,
            builtin: map['builtin'] as bool? ?? false,
          );
        }(),
    ];
  }

  @override
  Future<List<String>> fetchRoleMembers(String roleId) async {
    final rows = await fetchAllPages(table: 'workspace_role_members', build: () => _client
        .from('workspace_role_members')
        .select('member_id')
        .eq('role_id', roleId)
        .order('id', ascending: true));
    return [
      for (final row in rows as List)
        '${Map<String, dynamic>.from(row as Map)['member_id']}',
    ];
  }

  @override
  Future<Map<String, Set<String>>> fetchAssignments(String workspaceId) async {
    final rows = await fetchAllPages(table: 'workspace_role_members', build: () => _client
        .from('workspace_role_members')
        .select('member_id, role_id')
        .eq('workspace_id', workspaceId)
        .order('id', ascending: true));
    final out = <String, Set<String>>{};
    for (final row in rows as List) {
      final map = Map<String, dynamic>.from(row as Map);
      (out['${map['member_id']}'] ??= <String>{}).add('${map['role_id']}');
    }
    return out;
  }

  @override
  Future<Set<WorkspacePermission>> fetchRightsIMayGive(String workspaceId) async {
    final names = await _client.rpc<dynamic>('role_rights_i_may_give', params: {'p_workspace_id': workspaceId});
    return {
      for (final name in names as List)
        for (final p in WorkspacePermission.values)
          if (p.wireName == '$name') p,
    };
  }

  @override
  Future<String> setRole(String workspaceId, WorkspaceRole role) async {
    final answer = await _client.rpc<dynamic>('request_workspace_role', params: {
      'p_workspace_id': workspaceId,
      'p_key': role.key,
      'p_permissions': [for (final p in role.permissions) p.wireName],
      'p_names': role.names,
      'p_sort_order': role.sortOrder,
      'p_active': role.active,
    });
    return applyOrPending(answer, idKey: 'role_id');
  }

  @override
  Future<void> renameAdministrator(
    String workspaceId,
    Map<String, String> names,
  ) =>
      _client.rpc<void>('rename_administrator_role', params: {
        'p_workspace_id': workspaceId,
        'p_names': names,
      });

  @override
  Future<void> setInvitationRoles(
    String workspaceId,
    String code,
    List<String> roleKeys,
  ) =>
      _client.rpc<void>('set_invitation_roles', params: {
        'p_workspace_id': workspaceId,
        'p_code': code,
        'p_role_keys': roleKeys,
      });

  @override
  Future<void> assignRole({
    required String memberId,
    required String roleId,
    required bool assign,
  }) =>
      _client.rpc<void>('assign_workspace_role', params: {
        'p_member_id': memberId,
        'p_role_id': roleId,
        'p_assign': assign,
      });
}
