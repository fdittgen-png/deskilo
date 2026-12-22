// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer groups over the server's functions. Every rule is the server's;
// this side sends and reads.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/customer_group.dart';

/// The customer groups on the server.
class SupabaseCustomerGroupRepository implements CustomerGroupRepository {
  const SupabaseCustomerGroupRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<CustomerGroup>> groups(String workspaceId) async {
    final rows = await _client.rpc<Object?>('customer_groups_v1', params: {'p_workspace_id': workspaceId});
    return rows is List ? [for (final row in rows) CustomerGroup.fromJson(row)] : const [];
  }

  @override
  Future<CustomerGroup> save(
    String workspaceId, {
    CustomerGroup? existing,
    required String code,
    required String name,
    required String requestId,
  }) async => CustomerGroup.fromJson(
    await _client.rpc<Object?>('save_customer_group_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_group': {
        if (existing != null) ...{'id': existing.id, 'revision': existing.revision},
        'code': code.trim(),
        'name': name.trim(),
      },
    }),
  );

  @override
  Future<void> setArchived(
    String workspaceId,
    CustomerGroup group, {
    required bool archived,
    required String requestId,
  }) async {
    await _client.rpc<Object?>('archive_customer_group_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_id': group.id,
      'p_archived': archived,
      'p_expected_revision': group.revision,
    });
  }

  @override
  Future<void> give(String workspaceId, String subjectId, String? groupId) async {
    await _client.rpc<Object?>('set_customer_group_v1', params: {
      'p_workspace_id': workspaceId,
      'p_subject': subjectId,
      'p_group_id': groupId,
    });
  }
}
