// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The prices of the rooms hired, on the server: what a reservation would cost, what was kept with one, and the customer
// each practitioner is invoiced as. A read is tried again on a dropped connection; setting a customer twice sets the same
// one, and is not.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/retry.dart';
import '../../money/domain/standalone_invoice.dart' show StandaloneIssued;
import '../domain/session_room_hire.dart';

/// The hire of rooms, asked of the server.
class SupabaseSessionRoomHire implements SessionRoomHirePort {
  SupabaseSessionRoomHire(this._client);

  final SupabaseClient _client;

  /// The read [function], tried again when the connection dropped.
  Future<Object?> _read(String function, Map<String, Object?> params) =>
      retryTransient(function, () => _client.rpc<Object?>(function, params: params));

  @override
  Future<RoomHireQuote> quote(RoomHireAsk ask) async => RoomHireQuote.fromJson(
    await _read('session_room_hire_quote_v1', {
      'p_workspace_id': ask.workspaceId,
      'p_room_id': ask.roomId,
      'p_starts_at': ask.from.toUtc().toIso8601String(),
      'p_ends_at': ask.to.toUtc().toIso8601String(),
      'p_practitioner_id': ask.practitionerId,
      'p_reservation_id': ask.reservationId,
    }),
  );

  @override
  Future<RoomHireRecord> record(String workspaceId, String reservationId) async => RoomHireRecord.fromJson(
    await _read('session_room_hire_v1', {'p_workspace_id': workspaceId, 'p_reservation_id': reservationId}),
  );

  @override
  Future<Map<String, String>> customers(String workspaceId) async {
    final rows = await fetchConfigurationList(
      table: 'session_practitioner_billing_customers',
      build: () => _client
          .from('session_practitioner_billing_customers')
          .select('practitioner_id, member_id')
          .eq('workspace_id', workspaceId)
          .order('practitioner_id', ascending: true),
    );
    return {for (final row in rows) '${row['practitioner_id']}': '${row['member_id']}'};
  }

  @override
  Future<void> linkCustomer(String workspaceId, String practitionerId, String? memberId) => _client.rpc<void>(
    'session_practitioner_billing_customer_set_v1',
    params: {'p_workspace_id': workspaceId, 'p_practitioner_id': practitionerId, 'p_member_id': memberId},
  );

  /// Sent once: whoever asks again does so with the same [requestId].
  @override
  Future<StandaloneIssued> invoice(String workspaceId, {required String reservationId, required String requestId}) async =>
      StandaloneIssued.fromJson(
        await _client.rpc<Object?>(
          'session_room_hire_invoice_v1',
          params: {'p_workspace_id': workspaceId, 'p_reservation_id': reservationId, 'p_request_id': requestId},
        ),
      );
}
