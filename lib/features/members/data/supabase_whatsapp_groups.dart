// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups on the server of the selected business.
import 'dart:convert' show jsonDecode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/failure/saved_as_seen.dart';
import '../../directory/domain/whatsapp_handover.dart' show whatsappHandoverRpc;
import '../domain/whatsapp_group.dart';
import '../domain/whatsapp_group_refusal.dart';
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

  /// Runs [call] and turns what the server refuses into words the pages know: values that moved since [seen], or what is wrong.
  Future<T> _told<T>(Future<T> Function() call, {Map<String, Object?> seen = const {}}) async {
    try {
      return await call();
    } on Object catch (e, st) {
      final details = serverErrorDetails(e);
      final moved = serverErrorCode(e) == DkCode.dk409 && seen.isNotEmpty ? ValuesChangedMeanwhile.fromDetail(_decoded(details), seen: seen) : null;
      final refused = moved ?? WhatsappGroupRefused.of(serverErrorCode(e), details);
      if (refused != null) Error.throwWithStackTrace(refused, st);
      rethrow;
    }
  }

  /// The [details] of a refusal as JSON; null when they are a plain word.
  static Object? _decoded(String? details) => details == null || !details.startsWith('{') ? null : jsonDecode(details);

  @override
  Future<OpenedWhatsappGroup> open(String workspaceId, String groupId) => _told(() async {
    final group = JsonReader.of(
      await _client.rpc<Object?>('whatsapp_group_open_v1', params: {'p_workspace_id': workspaceId, 'p_group_id': groupId}),
      context: 'whatsapp_group_open_v1',
    );
    return (
      id: group.string('id'),
      name: group.string('name'),
      purpose: group.string('purpose'),
      link: group.string('link'),
      linkVersion: group.integer('link_version'),
    );
  });

  @override
  Future<void> markJoined(String workspaceId, String groupId, {required String requestId, required bool joined}) =>
      _mark(workspaceId, groupId, requestId, (mark: 'joined', on: joined, linkVersion: null));

  @override
  Future<bool> markBroken(String workspaceId, String groupId, {required String requestId, required bool broken, required int linkVersion}) =>
      _mark(workspaceId, groupId, requestId, (mark: 'broken', on: broken, linkVersion: linkVersion));

  /// Sends one mark and answers whether it was counted.
  Future<bool> _mark(String workspaceId, String groupId, String requestId, ({String mark, bool on, int? linkVersion}) said) async {
    final answer = await _told(() => _client.rpc<Object?>(
      'whatsapp_group_mark_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_group_id': groupId,
        'p_request_id': requestId,
        'p_mark': said.mark,
        'p_on': said.on,
        'p_link_version': said.linkVersion,
      },
    ));
    return JsonReader.of(answer, context: 'whatsapp_group_mark_v1').isTrue('counted');
  }

  @override
  Future<List<ManagedWhatsappGroup>> all(String workspaceId) async {
    final answer = await _told(() => _client.rpc<List<Object?>>('whatsapp_groups_v1', params: {'p_workspace_id': workspaceId}));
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
      await _told(
        () => _client.rpc<Object?>(
          'whatsapp_group_save_v1',
          params: {'p_workspace_id': workspaceId, 'p_group_id': groupId, 'p_request_id': requestId, 'p_seen': seen, 'p_changes': changes},
        ),
        seen: seen,
      ),
      context: 'whatsapp_group_save_v1',
    );
    return (id: answer.string('id'), becameRestricted: answer.isTrue('became_restricted'));
  }

  @override
  Future<void> arrange(String workspaceId, List<String> groupIds) =>
      _told(() => _client.rpc<void>('whatsapp_groups_order_v1', params: {'p_workspace_id': workspaceId, 'p_group_ids': groupIds}));

  @override
  Future<void> chooseForOlderApps(String workspaceId, String? groupId) =>
      _told(() => _client.rpc<void>('whatsapp_group_older_apps_v1', params: {'p_workspace_id': workspaceId, 'p_group_id': groupId}));

  @override
  Future<void> delete(String workspaceId, String groupId) =>
      _told(() => _client.rpc<void>('whatsapp_group_delete_v1', params: {'p_workspace_id': workspaceId, 'p_group_id': groupId}));

  @override
  Future<ConversationWhatsapp> ofConversation(String conversationId) async =>
      conversationWhatsappOf(await _client.rpc<Object?>('conversation_whatsapp_group_v1', params: {'p_conversation': conversationId}));

  @override
  Future<void> tieConversation(String conversationId, {required String? groupId, required String? seen}) => _told(
    () => _client.rpc<void>('conversation_whatsapp_group_set_v1', params: {'p_conversation': conversationId, 'p_group_id': groupId, 'p_seen': seen}),
  );

  @override
  Future<Map<String, String>> wordsAlong(String conversationId, List<String> messageIds) async {
    // the server judges here as it does between two people: what may not be forwarded is missing in the answer
    final answer = await _client.rpc<Object?>(
      whatsappHandoverRpc,
      params: {'p_kind': 'conversation', 'p_conversation': conversationId, 'p_messages': messageIds},
    );
    final words = JsonReader.of(answer, context: whatsappHandoverRpc).objectOrEmpty('messages');
    return {for (final MapEntry(:key, :value) in words.entries) key: '$value'};
  }

  @override
  Future<List<WhatsappLeaver>> toTakeOut(String workspaceId) async {
    final answer = await _client.rpc<List<Object?>>('whatsapp_groups_take_out_v1', params: {'p_workspace_id': workspaceId});
    return [for (final leaver in answer) whatsappLeaverOf(leaver)];
  }

  @override
  Future<void> takenOut(String workspaceId, String leaverId) =>
      _told(() => _client.rpc<void>('whatsapp_group_taken_out_v1', params: {'p_workspace_id': workspaceId, 'p_mark_id': leaverId}));
}
