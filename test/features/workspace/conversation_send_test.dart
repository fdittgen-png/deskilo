// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5153 -- a conversation message goes with its request id to
// send_conversation_message_v2; a server from before 1196 takes it as
// released apps send it; any other refusal is said, never sent twice.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/workspace/data/conversation_send.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  late List<(String, Map<String, Object?>)> calls;
  PostgrestException? refuseV2;

  Future<void> rpc(String name, Map<String, Object?> params) async {
    calls.add((name, params));
    if (name == 'send_conversation_message_v2' && refuseV2 != null) throw refuseV2!;
  }

  setUp(() {
    calls = [];
    refuseV2 = null;
  });

  test('with a request id, the message goes once through the v2 function', () async {
    await sendConversationOnce(rpc, conversationId: 'c-1', body: 'Hi', requestId: 'r-1');
    expect(calls.single.$1, 'send_conversation_message_v2');
    expect(calls.single.$2, {'p_conversation_id': 'c-1', 'p_body': 'Hi', 'p_request_id': 'r-1'});
  });

  test('without a request id, the released function', () async {
    await sendConversationOnce(rpc, conversationId: 'c-1', body: 'Hi');
    expect(calls.single.$1, 'send_conversation_message');
  });

  test('a server before 1196 takes the message without its id', () async {
    refuseV2 = const PostgrestException(message: 'Could not find the function', code: PgCode.pgrstFunctionNotFound);
    await sendConversationOnce(rpc, conversationId: 'c-1', body: 'Hi', requestId: 'r-1');
    expect([for (final c in calls) c.$1], ['send_conversation_message_v2', 'send_conversation_message']);
    expect(calls.last.$2, {'p_conversation_id': 'c-1', 'p_body': 'Hi'});
  });

  test('any other refusal is said and not sent again', () async {
    refuseV2 = const PostgrestException(message: 'not in this conversation', code: DkCode.dkn01);
    await expectLater(
        sendConversationOnce(rpc, conversationId: 'c-1', body: 'Hi', requestId: 'r-1'), throwsA(isA<PostgrestException>()));
    expect(calls, hasLength(1));
  });
}
