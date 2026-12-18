// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- the rosters on the server (1097): the sessions of a day, a session's people, a check-in and the mark
// of who did not come. A read is retried on a dropped connection; a command never is here -- the commands resend it with
// the same request id (recovery).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_clients.dart';
import '../domain/session_roster.dart';

class SupabaseSessionRoster implements SessionRosterPort {
  SupabaseSessionRoster(this._client);

  final SupabaseClient _client;

  @override
  Future<List<RosterDaySession>> day(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    bool mine = true,
  }) async {
    final rows = await retryTransient(
      'session_my_day_v1',
      () => _client.rpc<Object?>(
        'session_my_day_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_from': from.toUtc().toIso8601String(),
          'p_to': to.toUtc().toIso8601String(),
          'p_mine': mine,
        },
      ),
    );
    return [for (final row in rows as List) RosterDaySession.fromJson(row)];
  }

  @override
  Future<SessionRoster> roster(String workspaceId, String sessionId) async =>
      SessionRoster.fromJson(
        await retryTransient(
          'session_roster_v1',
          () => _client.rpc<Object?>(
            'session_roster_v1',
            params: {'p_workspace_id': workspaceId, 'p_session_id': sessionId},
          ),
        ),
      );

  @override
  Future<RosterAnswer> checkIn(
    String workspaceId, {
    required String requestId,
    required String bookingId,
  }) async => RosterAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_check_in_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_booking_id': bookingId,
      },
    ),
  );

  @override
  Future<RosterAnswer> markAttendance(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required bool came,
  }) async => RosterAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_mark_attendance_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_booking_id': bookingId,
        'p_came': came,
      },
    ),
  );

  @override
  Future<RosterAnswer> reportLateCheckIn(
    String workspaceId, {
    required String requestId,
    required String bookingId,
  }) async => RosterAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_late_check_in_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_booking_id': bookingId,
      },
    ),
  );

  @override
  Future<RosterAnswer> walkIn(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  }) async => RosterAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_walk_in_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_session_id': sessionId,
        'p_member_id': switch (client) {
          ExistingClient(:final client) => client.memberId,
          NewClient() => null,
        },
        'p_client': switch (client) {
          NewClient(:final name) => name.toJson(),
          ExistingClient() => null,
        },
      },
    ),
  );
}
