// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- bookings on the server: the sessions to come (`sessions` with their service's name) and their
// places (`session_places_v1`, 1080), the person's own bookings, and the two commands of 1078. A read is retried on a
// dropped connection; a command never is here -- the commands resend it with the same request id (recovery).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_booking.dart';

/// The most rows one read answers: two weeks of a business's sessions, or a person's bookings, stay far below it.
const _rowCap = 1000;

class SupabaseSessionBooking implements SessionBookingPort {
  SupabaseSessionBooking(this._client);

  final SupabaseClient _client;

  @override
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to}) async {
    final rows = await retryTransient(
      'sessions_upcoming',
      () => _client
          .from('sessions')
          .select('id, starts_at, ends_at, capacity, offered_price_minor, course_series_id, services(name)')
          .eq('workspace_id', workspaceId)
          .eq('state', 'scheduled')
          .gte('starts_at', from.toUtc().toIso8601String())
          .lt('starts_at', to.toUtc().toIso8601String())
          .order('starts_at', ascending: true)
          .limit(_rowCap),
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
          ),
    ];
  }

  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) async {
    final rows = await retryTransient(
      'session_bookings_mine',
      () => _client
          .from('session_bookings')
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
}
