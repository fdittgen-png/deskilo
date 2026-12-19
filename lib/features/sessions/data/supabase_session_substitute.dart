// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5255 -- a substitute asked for through the server (`session_substitute_request_v1`, 1221).
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/session_substitute.dart';

class SupabaseSessionSubstitute implements SessionSubstitutePort {
  const SupabaseSessionSubstitute(this._client);

  final SupabaseClient _client;

  @override
  Future<SubstituteAnswer> ask(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String note,
  }) async => SubstituteAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_substitute_request_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_session_id': sessionId,
        'p_request_id': requestId,
        'p_note': note,
      },
    ),
  );
}
