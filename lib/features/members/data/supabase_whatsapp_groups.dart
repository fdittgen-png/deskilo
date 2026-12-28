// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups on the server of the selected business.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/whatsapp_group.dart';
import 'whatsapp_group_rows.dart';

/// Reads and writes the groups through the server's functions, which check at every call who asks.
class SupabaseWhatsappGroups implements WhatsappGroupRepository {
  const SupabaseWhatsappGroups(this._client);

  final SupabaseClient _client;

  @override
  Future<List<MyWhatsappGroup>> mine(String workspaceId) async {
    final answer = await _client.rpc<List<Object?>>('my_whatsapp_groups_v1', params: {'p_workspace_id': workspaceId});
    return [for (final group in answer) myWhatsappGroupOf(group)];
  }

  @override
  Future<String> open(String workspaceId, String groupId) async => JsonReader.of(
    await _client.rpc<Object?>('whatsapp_group_open_v1', params: {'p_workspace_id': workspaceId, 'p_group_id': groupId}),
    context: 'whatsapp_group_open_v1',
  ).string('link');

  @override
  Future<void> markJoined(String workspaceId, String groupId, {required String requestId, required bool joined}) =>
      _mark(workspaceId, groupId, requestId, (mark: 'joined', on: joined, linkVersion: null));

  @override
  Future<bool> markBroken(String workspaceId, String groupId, {required String requestId, required bool broken, required int linkVersion}) =>
      _mark(workspaceId, groupId, requestId, (mark: 'broken', on: broken, linkVersion: linkVersion));

  /// Sends one mark and answers whether it was counted.
  Future<bool> _mark(String workspaceId, String groupId, String requestId, ({String mark, bool on, int? linkVersion}) said) async {
    final answer = await _client.rpc<Object?>(
      'whatsapp_group_mark_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_group_id': groupId,
        'p_request_id': requestId,
        'p_mark': said.mark,
        'p_on': said.on,
        'p_link_version': said.linkVersion,
      },
    );
    return JsonReader.of(answer, context: 'whatsapp_group_mark_v1').isTrue('counted');
  }

  @override
  Future<List<ManagedWhatsappGroup>> all(String workspaceId) async {
    final answer = await _client.rpc<List<Object?>>('whatsapp_groups_v1', params: {'p_workspace_id': workspaceId});
    return [for (final group in answer) managedWhatsappGroupOf(group)];
  }

  @override
  Future<WhatsappGroupSaved> save(
    String workspaceId, {
    required String? groupId,
    required String requestId,
    required Map<String, Object?> seen,
    required Map<String, Object?> changes,
  }) async {
    final answer = JsonReader.of(
      await _client.rpc<Object?>(
        'whatsapp_group_save_v1',
        params: {'p_workspace_id': workspaceId, 'p_group_id': groupId, 'p_request_id': requestId, 'p_seen': seen, 'p_changes': changes},
      ),
      context: 'whatsapp_group_save_v1',
    );
    return (id: answer.string('id'), becameRestricted: answer.isTrue('became_restricted'));
  }

  @override
  Future<void> order(String workspaceId, List<String> groupIds) =>
      _client.rpc<void>('whatsapp_groups_order_v1', params: {'p_workspace_id': workspaceId, 'p_group_ids': groupIds});

  @override
  Future<void> chooseForOlderApps(String workspaceId, String? groupId) =>
      _client.rpc<void>('whatsapp_group_older_apps_v1', params: {'p_workspace_id': workspaceId, 'p_group_id': groupId});

  @override
  Future<void> delete(String workspaceId, String groupId) =>
      _client.rpc<void>('whatsapp_group_delete_v1', params: {'p_workspace_id': workspaceId, 'p_group_id': groupId});
}
