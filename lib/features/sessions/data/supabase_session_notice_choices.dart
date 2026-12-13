// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 (studio S10) -- a person's session notice choices, read and changed on the business's own client through
// session_notice_choices_v1 and session_notice_choice_set_v1. Both are safe to send again: a dropped connection is
// retried, and saying the same choice twice changes nothing.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_notice_choices.dart';

class SupabaseSessionNoticeChoices implements SessionNoticeChoicesPort {
  SupabaseSessionNoticeChoices(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SessionNoticeChoice>> choices(String workspaceId) async =>
      sessionNoticeChoicesFromJson(
        await retryTransient(
          'session_notice_choices',
          () => _client.rpc<Object?>(
            'session_notice_choices_v1',
            params: {'p_workspace_id': workspaceId},
          ),
        ),
      );

  @override
  Future<List<SessionNoticeChoice>> choose(
    String workspaceId,
    SessionNoticeKind kind, {
    required bool enabled,
  }) async => sessionNoticeChoicesFromJson(
    await retryTransient(
      'session_notice_choice_set',
      () => _client.rpc<Object?>(
        'session_notice_choice_set_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_kind': kind.wire,
          'p_enabled': enabled,
        },
      ),
    ),
  );
}
