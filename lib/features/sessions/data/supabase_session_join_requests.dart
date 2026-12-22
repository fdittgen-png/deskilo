// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Requests to join a class on the server: the list a person or a decider reads (`session_join_requests_v1`), the three
// commands (send, decide, withdraw), each with its request id so a resend is answered once, and a session's own way to
// join (`session_join_mode_set_v1`). A read is retried on a dropped connection; a command never is here -- the commands
// resend it with the same request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_join_requests.dart';
import 'supabase_session_booking.dart' show sessionsTable;

class SupabaseSessionJoinRequests implements SessionJoinRequestPort {
  SupabaseSessionJoinRequests(this._client);

  final SupabaseClient _client;

  @override
  Future<List<JoinRequest>> waiting(String workspaceId, {String? sessionId}) =>
      _list(workspaceId, sessionId: sessionId, mine: false);

  @override
  Future<List<JoinRequest>> mine(String workspaceId) =>
      _list(workspaceId, mine: true);

  Future<List<JoinRequest>> _list(
    String workspaceId, {
    String? sessionId,
    required bool mine,
  }) async {
    final rows = await retryTransient(
      'session_join_requests_v1',
      () => _client.rpc<Object?>(
        'session_join_requests_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_session_id': sessionId,
          'p_mine': mine,
        },
      ),
    );
    return [for (final row in rows as List) JoinRequest.fromJson(row)];
  }

  @override
  Future<JoinRequestAnswer> send(
    String workspaceId, {
    required String requestId,
    String? sessionId,
    String? courseSeriesId,
    required String memberId,
    String? message,
  }) async => JoinRequestAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_join_request_send_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_session_id': sessionId,
        'p_course_series_id': courseSeriesId,
        'p_member_id': memberId,
        'p_message': message,
      },
    ),
  );

  @override
  Future<JoinRequestAnswer> decide(
    String workspaceId, {
    required String requestId,
    required String joinRequestId,
    required bool accept,
    String? reason,
  }) async => JoinRequestAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_join_request_decide_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_join_request_id': joinRequestId,
        'p_accept': accept,
        'p_reason': reason,
      },
    ),
  );

  @override
  Future<JoinRequestAnswer> withdraw(
    String workspaceId, {
    required String requestId,
    required String joinRequestId,
  }) async => JoinRequestAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_join_request_withdraw_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_join_request_id': joinRequestId,
      },
    ),
  );

  /// The session's `join_mode` and its service's `session_join`, both read by whoever manages the services.
  @override
  Future<SessionJoinChoice> joinModeOf(
    String workspaceId,
    String sessionId,
  ) async {
    final row = await retryTransient(
      'session_join_mode',
      () => _client
          .from(sessionsTable)
          .select('join_mode, services(session_join)')
          .eq('workspace_id', workspaceId)
          .eq('id', sessionId)
          .single(),
    );
    final r = JsonReader.of(row, context: 'sessions');
    return SessionJoinChoice(
      own: SessionJoinMode.of(r.stringOrNull('join_mode')),
      service: SessionJoinMode.of(
        JsonReader.of(
          row['services'] ?? const {},
          context: 'services',
        ).stringOrNull('session_join'),
      ),
    );
  }

  @override
  Future<SessionJoinMode> setJoinMode(
    String workspaceId,
    String sessionId,
    SessionJoinMode? mode,
  ) async {
    final answer = await _client.rpc<Object?>(
      'session_join_mode_set_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_session_id': sessionId,
        'p_mode': mode?.wire,
      },
    );
    return SessionJoinMode.of(
          JsonReader.of(
            answer,
            context: 'session_join_mode_set_v1',
          ).stringOrNull('effective'),
        ) ??
        SessionJoinMode.direct;
  }
}
