// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A personal and a group message are sent with their request id, so a send repeated after a lost answer is written
// once. A server from before these functions gets the message as released apps send it, without the id.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/backend/released_call.dart';

/// Sends [body] to [recipient] through [client] under [requestId]: the conversation it landed in.
Future<String> sendAccountMessageOnce(
  SupabaseClient client, {
  required String recipient,
  required String body,
  required String requestId,
}) {
  final message = {
    'p_recipient': recipient,
    'p_body': body,
    'p_expected_account': client.auth.currentUser?.id,
  };
  return callOrReleased(
    client,
    function: 'send_account_message_v2',
    call: () async => _conversation(
      await client.rpc<Object?>('send_account_message_v2', params: {...message, 'p_request_id': requestId}),
    ),
    released: () async => (await client.rpc<Object?>('send_account_message', params: message)).toString(),
  );
}

/// Sends [body] into [group] through [client] under [requestId]: the group.
Future<String> sendGroupMessageOnce(
  SupabaseClient client, {
  required String group,
  required String body,
  required String requestId,
}) {
  final message = {
    'p_group': group,
    'p_body': body,
    'p_expected_account': client.auth.currentUser?.id,
  };
  return callOrReleased(
    client,
    function: 'send_account_group_message_v2',
    call: () async => _conversation(
      await client.rpc<Object?>('send_account_group_message_v2', params: {...message, 'p_request_id': requestId}),
    ),
    released: () async {
      // It answers the message, not the group.
      await client.rpc<Object?>('send_account_group_message', params: message);
      return group;
    },
  );
}

/// The conversation an answer of the senders names.
String _conversation(Object? answer) => (answer! as Map)['conversation_id'] as String;
