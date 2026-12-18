// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5153 -- a workspace conversation message is sent with its request id, so
// a send repeated after a lost answer is written once
// (send_conversation_message_v2, 1200). A server from before 1200 has no such
// function: the message then goes as released apps send it, without the id.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/backend/schema_version.dart' show isMissingFunction;
import '../../../core/trace/trace_logger.dart';

/// Calls the RPC [name] with [params].
typedef ConversationRpc = Future<void> Function(String name, Map<String, Object?> params);

Future<void> sendConversationOnce(
  ConversationRpc rpc, {
  required String conversationId,
  required String body,
  String? requestId,
}) async {
  final released = {'p_conversation_id': conversationId, 'p_body': body};
  if (requestId == null) return rpc('send_conversation_message', released);
  try {
    await rpc('send_conversation_message_v2', {...released, 'p_request_id': requestId});
  } on Object catch (e, st) {
    if (e is! PostgrestException || !isMissingFunction(e)) rethrow;
    TraceLogger.instance.log(TraceLevel.info, 'messaging', 'server before 1200: message sent without its request id',
        stackTrace: st);
    await rpc('send_conversation_message', released);
  }
}
