// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Room reservations on the server: the holds of some days, whom the caller may reserve for, which rooms are free at a time,
// and the three commands, each with its request id. A read is retried on a dropped connection; a command never is here:
// the commands ask for its outcome and send it again with the same request id.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/retry.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_room_reservations.dart';

class SupabaseSessionRoomReservations implements SessionRoomReservationPort {
  SupabaseSessionRoomReservations(this._client);

  final SupabaseClient _client;

  /// The read [function], tried again when the connection dropped.
  Future<Object?> _read(String function, Map<String, Object?> params) =>
      retryTransient(function, () => _client.rpc<Object?>(function, params: params));

  @override
  Future<List<RoomHold>> holds(String workspaceId, {required DateTime from, required DateTime to}) async {
    try {
      final rows = await _read('session_room_reservations_v1', {
        'p_workspace_id': workspaceId,
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
      });
      return [for (final row in rows as List) RoomHold.fromJson(row)];
    } on Object catch (e, st) {
      final failure = appFailureFrom(e);
      if (failure is! Refusal || failure.code != PgCode.pgrstFunctionNotFound) rethrow;
      // an installation from before the reservations holds none: its rosters and its planner open as they did
      TraceLogger.instance.warn('sessions', 'this server keeps no room reservations', error: e, stackTrace: st);
      return const [];
    }
  }

  @override
  Future<RoomReserveOptions> options(String workspaceId) async =>
      RoomReserveOptions.fromJson(await _read('session_room_reserve_options_v1', {'p_workspace_id': workspaceId}));

  @override
  Future<List<RoomAvailability>> rooms(RoomCheck check) async {
    final rows = await _read('session_room_reserve_check_v1', {
      'p_workspace_id': check.workspaceId,
      'p_purpose': check.purpose.wire,
      'p_starts_at': check.from.toUtc().toIso8601String(),
      'p_ends_at': check.to.toUtc().toIso8601String(),
      'p_reservation_id': check.movingId,
    });
    return [for (final row in rows as List) RoomAvailability.fromJson(row, encode: jsonEncode)];
  }

  @override
  Future<RoomReservationAnswer> reserve(
    String workspaceId, {
    required String requestId,
    required RoomReserveRequest request,
  }) => _command('reserve_session_room_once', {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_room_id': request.roomId,
    'p_purpose': request.purpose.wire,
    'p_starts_at': request.startsAt.toUtc().toIso8601String(),
    'p_ends_at': request.endsAt.toUtc().toIso8601String(),
    'p_practitioner_id': request.practitionerId,
    'p_note': request.note.trim().isEmpty ? null : request.note.trim(),
  });

  @override
  Future<RoomReservationAnswer> move(
    String workspaceId, {
    required String requestId,
    required String reservationId,
    required String roomId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) => _command('move_session_room_reservation_v1', {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_reservation_id': reservationId,
    'p_starts_at': startsAt.toUtc().toIso8601String(),
    'p_ends_at': endsAt.toUtc().toIso8601String(),
    'p_room_id': roomId,
  });

  @override
  Future<RoomReservationAnswer> cancel(String workspaceId, {required String requestId, required String reservationId}) =>
      _command('cancel_session_room_reservation_v1', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_reservation_id': reservationId,
      });

  @override
  Future<RoomReservationAnswer?> outcome(String workspaceId, String requestId) async {
    final answer = await _read('session_request_outcome', {'p_workspace_id': workspaceId, 'p_request_id': requestId});
    return answer == null ? null : RoomReservationAnswer.fromJson(answer);
  }

  /// The command [function], sent once: its answer, or the server's refusal thrown.
  Future<RoomReservationAnswer> _command(String function, Map<String, Object?> params) async =>
      RoomReservationAnswer.fromJson(await _client.rpc<Object?>(function, params: params));
}
