// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5253 -- the session notes through the server (`session_note_v1`, `session_note_write_v1`, 1230).
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/session_note.dart';

class SupabaseSessionNote implements SessionNotePort {
  const SupabaseSessionNote(this._client);

  final SupabaseClient _client;

  @override
  Future<SessionNote> read(
    String workspaceId, {
    required String sessionId,
  }) async => SessionNote.fromJson(
    await _client.rpc<Object?>(
      'session_note_v1',
      params: {'p_workspace_id': workspaceId, 'p_session_id': sessionId},
    ),
  );

  @override
  Future<SessionNote> write(
    String workspaceId, {
    required String sessionId,
    required String text,
  }) async => SessionNote.fromJson(
    await _client.rpc<Object?>(
      'session_note_write_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_session_id': sessionId,
        'p_note': text,
      },
    ),
  );
}
