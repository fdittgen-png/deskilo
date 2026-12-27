// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The change of a member's status on the server: by its request id, and as every released app sends it where the server
// takes none yet.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/data/released_call.dart';
import '../../../core/validation/pending_validation.dart';
import '../domain/member.dart';

/// Changes the status of [memberId], or throws [PendingValidationException] where a validator decides it. With a
/// [requestId] the same request gets its first answer again.
Future<void> sendMemberStatus(SupabaseClient client, String memberId, MemberStatus status, {String? requestId}) async {
  Future<Object?> send(Map<String, String> request) => client.rpc<Object?>(
    'request_member_status_change',
    params: {'p_member_id': memberId, 'p_status': status.name, ...request},
  );
  final answer = requestId == null
      ? await send(const {})
      : await callOrReleased(
          client,
          function: 'request_member_status_change',
          call: () => send({'p_request_id': requestId}),
          released: () => send(const {}),
        );
  applyOrPendingVoid(answer);
}
