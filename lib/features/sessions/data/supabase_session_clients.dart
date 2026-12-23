// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 and #4356 -- the practitioner's clients on the server: `session_clients_v1`,
// `session_book_for_client_options_v1` and `appointment_book_for_client_v1`. A read is retried on a dropped connection;
// the booking never is here -- the commands resend it with the same request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/appointments.dart';
import '../domain/session_clients.dart';

class SupabaseSessionClients implements SessionClientsPort {
  SupabaseSessionClients(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async {
    final rows = await retryTransient(
      'session_clients_v1',
      () => _client.rpc<Object?>('session_clients_v1', params: {'p_workspace_id': workspaceId, 'p_query': query}),
    );
    return [for (final row in rows as List) SessionClient.fromJson(row)];
  }

  @override
  Future<List<AppointmentService>> options(String workspaceId) async {
    final rows = await retryTransient(
      'session_book_for_client_options_v1',
      () => _client.rpc<Object?>('session_book_for_client_options_v1', params: {'p_workspace_id': workspaceId}),
    );
    return [for (final row in rows as List) clientAppointmentServiceOf(row)];
  }

  @override
  Future<ClientAppointmentAnswer> bookForClient(
    String workspaceId, {
    required String requestId,
    required String serviceId,
    required String practitionerId,
    required DateTime startsAt,
    required ClientChoice client,
  }) async => ClientAppointmentAnswer.fromJson(
    await _client.rpc<Object?>('appointment_book_for_client_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_service_id': serviceId,
      'p_practitioner_id': practitionerId,
      'p_starts_at': startsAt.toUtc().toIso8601String(),
      'p_member_id': switch (client) {
        ExistingClient(:final client) => client.memberId,
        NewClient() => null,
      },
      'p_client': switch (client) {
        NewClient(:final name) => name.toJson(),
        ExistingClient() => null,
      },
    }),
  );
}

/// A service booked as an appointment, as the options for a client answer it.
AppointmentService clientAppointmentServiceOf(Object? json) {
  final r = JsonReader.of(json, context: 'session_book_for_client_options_v1');
  return AppointmentService(
    id: r.string('id'),
    name: r.stringOr('name'),
    durationMinutes: r.intOrNull('duration_minutes') ?? 0,
    practitioners: [
      for (final p in r.list('practitioners'))
        if (JsonReader.of(p, context: 'session_book_for_client_options_v1.practitioners') case final q)
          AppointmentPractitioner(id: q.string('id'), name: q.stringOr('name')),
    ],
  );
}
