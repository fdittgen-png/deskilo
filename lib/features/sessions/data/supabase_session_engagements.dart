// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sessions waiting for their engagement, read through session_engagement_open_v1, and the choice of one, saved through
// session_engagement_set_v1 over the revision the session was read at.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/session_engagement_choice.dart';

class SupabaseSessionEngagements implements SessionEngagementPort {
  SupabaseSessionEngagements(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SessionEngagementWaiting>> waiting(String workspaceId) async {
    final rows = await _client.rpc<Object?>(
      'session_engagement_open_v1',
      params: {'p_workspace_id': workspaceId},
    );
    return [
      for (final row in (rows as List<Object?>?) ?? const [])
        SessionEngagementWaiting.fromJson(row),
    ];
  }

  @override
  Future<void> choose(
    String workspaceId,
    String sessionId,
    String engagementId, {
    required int expectedRevision,
  }) => _client.rpc<Object?>(
    'session_engagement_set_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_session_id': sessionId,
      'p_engagement_id': engagementId,
      'p_expected_revision': expectedRevision,
    },
  );
}
