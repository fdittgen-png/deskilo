// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- bookings on the server: the sessions to come (`sessions` with their service's name) and their
// places (`session_places_v1`, 1080), the person's own bookings, the two commands of 1078 and the person's own check-in
// (1097). #3636 (studio S7) -- the
// planner's week read from the same table: the one file that reads `sessions`. A read is retried on a
// dropped connection; a command never is here -- the commands resend it with the same request id (recovery).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/paged_fetch.dart' show fetchAllPages;
import '../../../core/data/retry.dart';
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/trace/trace_logger.dart';
import '../domain/appointment_terms.dart';
import '../domain/session_booking.dart';
import '../domain/session_join_requests.dart' show SessionJoinMode;
import '../domain/session_leaders.dart';
import '../domain/session_plan.dart';

/// The most rows one read answers: two weeks of a business's sessions, or a person's bookings, stay far below it.
const _rowCap = 1000;

/// #3631 -- the session and booking tables, spelled once: the timetable reads how many of an entry's sessions are booked.
const sessionsTable = 'sessions';
const sessionBookingsTable = 'session_bookings';

/// Who leads each session, embedded in a read of `sessions`: every member may read it, and the names are read apart.
const _leadersEmbedded = ', session_leaders(practitioner_id, role, position)';

/// The answer of [read] with the leaders embedded; from a server that has no such table, the same read without them.
Future<T> _withLeaders<T>(Future<T> Function(String embedded) read) async {
  try {
    return await read(_leadersEmbedded);
  } on Object catch (e, st) {
    if (serverErrorCode(e) != PgCode.pgrstNoRelationship) rethrow;
    TraceLogger.instance.log(TraceLevel.debug, 'sessions', 'the server knows no leaders', error: e, stackTrace: st);
    return read('');
  }
}

/// The leaders embedded in a row of `sessions`, in their order; empty where the row holds none.
List<SessionLeader> _leadersIn(Map<String, Object?> row) {
  final read = [
    for (final l in JsonReader.of(row, context: 'sessions').list('session_leaders'))
      JsonReader.of(l, context: 'session_leaders'),
  ]..sort((a, b) => a.integer('position').compareTo(b.integer('position')));
  return [for (final l in read) SessionLeader(l.string('practitioner_id'), role: LeaderRole.of(l.stringOrNull('role')))];
}

class SupabaseSessionBooking implements SessionBookingPort, CancelTermsPort {
  SupabaseSessionBooking(this._client);

  final SupabaseClient _client;

  @override
  Future<CancelTerms> cancelTerms(String workspaceId, {required String bookingId}) async => CancelTerms.fromJson(
    await retryTransient(
      'session_cancel_terms_v1',
      () => _client.rpc<Object?>('session_cancel_terms_v1', params: {
        'p_workspace_id': workspaceId,
        'p_booking_id': bookingId,
      }),
    ),
  );

  @override
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to}) async {
    // #4689 -- the room's name and the practitioner's id (1065); the practitioner's name is read through 1103. #3634 -- the
    // service and its level, which Classes filters by; how the session is joined, its own way before its service's
    final rows = await _withLeaders(
      (leaders) => retryTransient(
        'sessions_upcoming',
        () => _client
            .from(sessionsTable)
            .select('id, starts_at, ends_at, capacity, offered_price_minor, course_series_id, practitioner_id, service_id, origin, join_mode, services(name, level, session_join), session_rooms(name)$leaders')
            .eq('workspace_id', workspaceId)
            .eq('state', 'scheduled')
            .gte('starts_at', from.toUtc().toIso8601String())
            .lt('starts_at', to.toUtc().toIso8601String())
            .order('starts_at', ascending: true)
            .limit(_rowCap),
      ),
    );
    final places = await retryTransient(
      'session_places_v1',
      () => _client.rpc<Object?>('session_places_v1', params: {
        'p_workspace_id': workspaceId,
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
      }),
    );
    final byId = {
      for (final p in places as List)
        if (JsonReader.of(p, context: 'session_places_v1') case final r)
          r.string('session_id'): (taken: r.intOrNull('taken') ?? 0, waiting: r.intOrNull('waiting') ?? 0),
    };
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: 'sessions') case final r)
          BookableSession(
            id: r.string('id'),
            serviceName: JsonReader.of(row['services'] ?? const {}, context: 'services').stringOr('name'),
            startsAt: r.dateTime('starts_at'),
            endsAt: r.dateTime('ends_at'),
            capacity: r.intOrNull('capacity') ?? 0,
            taken: byId[r.string('id')]?.taken ?? 0,
            waiting: byId[r.string('id')]?.waiting ?? 0,
            priced: (r.intOrNull('offered_price_minor') ?? 0) > 0,
            courseSeriesId: r.stringOrNull('course_series_id'),
            roomName: JsonReader.of(row['session_rooms'] ?? const {}, context: 'session_rooms').stringOr('name'),
            practitionerId: r.stringOr('practitioner_id'),
            serviceId: r.stringOr('service_id'),
            level: JsonReader.of(row['services'] ?? const {}, context: 'services').stringOr('level'),
            appointment: r.stringOrNull('origin') == 'appointment',
            leaders: _leadersIn(row),
            join: SessionJoinMode.of(r.stringOrNull('join_mode')) ??
                SessionJoinMode.of(
                  JsonReader.of(row['services'] ?? const {}, context: 'services').stringOrNull('session_join'),
                ),
          ),
    ];
  }

  @override
  Future<Map<String, SessionTeacher>> teachers(String workspaceId) async {
    final rows = await retryTransient(
      'session_teachers_v1',
      () => _client.rpc<Object?>('session_teachers_v1', params: {'p_workspace_id': workspaceId}),
    );
    return {
      for (final t in rows as List)
        if (JsonReader.of(t, context: 'session_teachers_v1') case final r)
          // an older server names only the teachers who agreed, and does not say so
          r.string('practitioner_id'): SessionTeacher(
            name: r.string('name'),
            agreed: r.boolOr('agreed', fallback: true),
          ),
    };
  }

  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) async {
    final rows = await retryTransient(
      'session_bookings_mine',
      () => _client
          .from(sessionBookingsTable)
          .select()
          .eq('workspace_id', workspaceId)
          .eq('member_id', memberId)
          .order('created_datetime', ascending: false)
          .limit(_rowCap),
    );
    return [for (final row in rows) MySessionBooking.fromRow(row)];
  }

  @override
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) async => SessionBookingAnswer.fromJson(
    await _client.rpc<Object?>('book_session_once', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_session_id': sessionId,
      'p_member_id': memberId,
    }),
  );

  @override
  Future<SessionBookingAnswer> cancel(String workspaceId, {required String requestId, required String bookingId}) async =>
      SessionBookingAnswer.fromJson(
        await _client.rpc<Object?>('cancel_session_booking', params: {
          'p_workspace_id': workspaceId,
          'p_request_id': requestId,
          'p_booking_id': bookingId,
        }),
      );

  @override
  Future<SessionBookingAnswer> move(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required String sessionId,
  }) async => SessionBookingAnswer.fromJson(
    await _client.rpc<Object?>('session_move_booking_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_booking_id': bookingId,
      'p_session_id': sessionId,
    }),
  );

  @override
  Future<SessionBookingAnswer> checkIn(String workspaceId, {required String requestId, required String bookingId}) async =>
      SessionBookingAnswer.fromJson(
        await _client.rpc<Object?>('session_check_in_me_v1', params: {
          'p_workspace_id': workspaceId,
          'p_request_id': requestId,
          'p_booking_id': bookingId,
        }),
      );
}

/// #4837 -- the most sessions one read of the planner takes: far above a busy month; past it the read fails, never cut short.
const _planRowCap = 50000;

/// The states of a booking that takes a place, as session_places_taken names them.
const _placeTakingStates = {'booked', 'held', 'offered', 'attended'};

/// #3636 -- the planner's week: every member reads the business's sessions (sessions_select), the planner's route asks
/// the right to manage the services. Drafts are left out. #4837 -- a month is read whole, page by page in a stable order
/// ([fetchAllPages]): the server answers at most its own page size per request, so one request could cut a busy month short.
class SupabaseSessionPlan implements SessionPlanReader {
  SupabaseSessionPlan(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async {
    final rows = await _withLeaders(
      (leaders) => fetchAllPages(
        table: sessionsTable,
        maxRows: _planRowCap,
        build: () => _client
            .from(sessionsTable)
            .select(
              'id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, state, revision, entry_id, '
              'recurrence_date, services(name), session_bookings(state)$leaders',
            )
            .eq('workspace_id', workspaceId)
            .neq('state', PlannedSessionState.draft.wire)
            .gte('starts_at', from.toUtc().toIso8601String())
            .lt('starts_at', to.toUtc().toIso8601String())
            .order('starts_at', ascending: true)
            .order('id', ascending: true),
      ),
    );
    return [for (final row in rows) plannedSessionOf(row)];
  }
}

/// A row of `sessions` (1065; its entry and recurrence date, 1074) with its service's name (`services(name)`); an unknown
/// state reads as unknown.
@visibleForTesting
PlannedSession plannedSessionOf(Map<String, Object?> row) {
  final r = JsonReader.of(row, context: 'sessions');
  return PlannedSession(
    id: r.string('id'),
    serviceId: r.string('service_id'),
    serviceName: JsonReader.of(row['services'] ?? const {}, context: 'services').stringOr('name'),
    practitionerId: r.string('practitioner_id'),
    roomId: r.stringOrNull('room_id'),
    startsAt: r.dateTime('starts_at'),
    endsAt: r.dateTime('ends_at'),
    capacity: r.intOrNull('capacity') ?? 0,
    state: PlannedSessionState.of(r.stringOrNull('state')),
    revision: r.intOrNull('revision') ?? 1,
    leaders: _leadersIn(row),
    entryId: r.stringOrNull('entry_id'),
    // #3636 the people holding a place: every booking not cancelled
    booked: [
      for (final b in r.list('session_bookings'))
        if (JsonReader.of(b, context: 'session_bookings').stringOrNull('state') != 'cancelled') b,
    ].length,
    placesTaken: [
      for (final b in r.list('session_bookings'))
        if (_placeTakingStates.contains(JsonReader.of(b, context: 'session_bookings').stringOrNull('state'))) b,
    ].length,
    recurrenceDate: switch (r.stringOrNull('recurrence_date')) {
      final d? => DateTime.parse(d),
      null => null,
    },
  );
}
