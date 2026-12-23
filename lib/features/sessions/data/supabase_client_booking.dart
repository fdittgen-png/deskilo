// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's booking of a client into a class on the server. A read is retried on a dropped connection; the booking never
// is here: the commands send it again with the same request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/client_booking.dart';
import '../domain/session_clients.dart';
import 'supabase_session_clients.dart' show clientAppointmentServiceOf;

/// The server's [ClientBookingPort].
class SupabaseClientBooking implements ClientBookingPort {
  SupabaseClientBooking(this._client);

  final SupabaseClient _client;

  @override
  Future<ClientBookingOptions> options(String workspaceId) async {
    final json = await retryTransient(
      'session_book_for_client_options_v2',
      () => _client.rpc<Object?>('session_book_for_client_options_v2', params: {'p_workspace_id': workspaceId}),
    );
    final r = JsonReader.of(json, context: 'session_book_for_client_options_v2');
    return ClientBookingOptions(
      appointments: [for (final a in r.list('appointments')) clientAppointmentServiceOf(a)],
      classes: [for (final c in r.list('classes')) ClientClass.fromJson(c)],
    );
  }

  @override
  Future<ClientPlace> place(String workspaceId, {required String sessionId, String? memberId}) async =>
      ClientPlace.fromJson(
        sessionId,
        await retryTransient(
          'session_client_place_v1',
          () => _client.rpc<Object?>('session_client_place_v1', params: {
            'p_workspace_id': workspaceId,
            'p_session_id': sessionId,
            'p_member_id': memberId,
          }),
        ),
      );

  @override
  Future<ClientBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  }) async => ClientBookingAnswer.fromJson(
    await _client.rpc<Object?>('session_book_for_client_v1', params: {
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
    }),
  );
}
