// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's reassignment of an appointment on the server (appointment_reassign_v1). Nothing is retried here: the
// person sends it again, with the same request id, and the server answers the same reassignment once.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/appointment_reassign.dart';

/// Sends a reassignment to the server's command.
class SupabaseAppointmentReassign implements AppointmentReassignPort {
  SupabaseAppointmentReassign(this._client);

  final SupabaseClient _client;

  @override
  Future<ReassignedAppointment> reassign(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String practitionerId,
    String? roomId,
  }) async => ReassignedAppointment.fromJson(
    await _client.rpc<Object?>(
      'appointment_reassign_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_session_id': sessionId,
        'p_practitioner_id': practitionerId,
        'p_room_id': roomId,
      },
    ),
  );
}
