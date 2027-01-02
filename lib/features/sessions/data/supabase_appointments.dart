// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- appointments on the server: the services booked as appointments (`services`, offered_as) with the
// practitioners who give them (`session_practitioner_services`) and may be named (the booking port's teachers), the free
// times (`session_free_times_v1`), the booking (`book_appointment_once`), 1176, and the move (`reschedule_appointment_once`), 1196. A read is retried on a dropped
// connection; the booking never is here -- the commands resend it with the same request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, isoDay;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../../../core/text/collation.dart';
import '../domain/appointment_terms.dart';
import '../domain/appointments.dart';
import '../domain/session_booking.dart';

/// The most services or practitioner links one read answers: far above a business's catalogue.
const _rowCap = 1000;

class SupabaseAppointments implements AppointmentPort, AppointmentTermsPort {
  SupabaseAppointments(this._client, this._booking);

  final SupabaseClient _client;

  @override
  Future<AppointmentTerms> terms(String workspaceId, {required String serviceId}) async => AppointmentTerms.fromJson(
    await retryTransient(
      'appointment_terms_v1',
      () => _client.rpc<Object?>('appointment_terms_v1', params: {
        'p_workspace_id': workspaceId,
        'p_service_id': serviceId,
      }),
    ),
  );

  /// The booking port: who among the practitioners may be named.
  final SessionBookingPort _booking;

  @override
  Future<List<AppointmentService>> services(String workspaceId) async {
    final rows = await retryTransient(
      'appointment_services',
      () => _client
          .from('services')
          .select('id, name, duration_minutes')
          .eq('workspace_id', workspaceId)
          .eq('offered_as', 'appointment')
          .eq('active', true)
          .not('duration_minutes', 'is', null)
          .order('name', ascending: true)
          .limit(_rowCap),
    );
    final links = await retryTransient(
      'appointment_practitioner_services',
      () => _client
          .from('session_practitioner_services')
          .select('practitioner_id, service_id')
          .eq('workspace_id', workspaceId)
          .limit(_rowCap),
    );
    final names = await _booking.teachers(workspaceId);
    final byService = <String, List<AppointmentPractitioner>>{};
    for (final l in links) {
      final r = JsonReader.of(l, context: 'session_practitioner_services');
      final id = r.string('practitioner_id');
      // a person books only with a practitioner who agreed to be shown
      if (names[id] case SessionTeacher(:final name, agreed: true)) {
        (byService[r.string('service_id')] ??= []).add(AppointmentPractitioner(id: id, name: name));
      }
    }
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: 'services') case final r)
          AppointmentService(
            id: r.string('id'),
            name: r.stringOr('name'),
            durationMinutes: r.intOrNull('duration_minutes') ?? 0,
            practitioners: [...?byService[r.string('id')]]..sort((a, b) => compareNames(a.name, b.name)),
          ),
    ];
  }

  @override
  Future<List<FreeTime>> freeTimes(
    String workspaceId, {
    required String serviceId,
    String? practitionerId,
    required DateTime day,
  }) async {
    final rows = await retryTransient(
      'session_free_times_v1',
      () => _client.rpc<Object?>('session_free_times_v1', params: {
        'p_workspace_id': workspaceId,
        'p_service_id': serviceId,
        'p_practitioner_id': practitionerId,
        'p_day': isoDay(day),
      }),
    );
    return [for (final row in rows as List) FreeTime.fromJson(row)];
  }

  @override
  Future<AppointmentAnswer> book(
    String workspaceId, {
    required String requestId,
    required String serviceId,
    String? practitionerId,
    required DateTime startsAt,
    required String memberId,
  }) async => AppointmentAnswer.fromJson(
    await _client.rpc<Object?>('book_appointment_once', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_service_id': serviceId,
      'p_practitioner_id': practitionerId,
      'p_starts_at': startsAt.toUtc().toIso8601String(),
      'p_member_id': memberId,
    }),
  );

  @override
  Future<AppointmentAnswer> reschedule(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    String? practitionerId,
    required DateTime startsAt,
  }) async => AppointmentAnswer.fromJson(
    await _client.rpc<Object?>('reschedule_appointment_once', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_booking_id': bookingId,
      'p_practitioner_id': practitionerId,
      'p_starts_at': startsAt.toUtc().toIso8601String(),
    }),
  );
}
