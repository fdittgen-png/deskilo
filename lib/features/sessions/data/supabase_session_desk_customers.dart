// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk on the server: `session_desk_customers_v1`, which scopes the answer to the caller's
// rights; and a customer's bookings for the pane beside it, read through the rows whoever manages the services may read.
// Each read is retried on a dropped connection; it changes nothing.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_desk_customers.dart';

/// The most bookings the pane reads for one customer: the latest, far more than a pane is scrolled through.
const _bookingCap = 200;

/// Reads the desk's customers through the server's scoped read.
class SupabaseDeskCustomers implements DeskCustomersPort {
  SupabaseDeskCustomers(this._client);

  final SupabaseClient _client;

  @override
  Future<DeskCustomers> read(String workspaceId) async => DeskCustomers.fromJson(
    await retryTransient(
      'session_desk_customers_v1',
      () => _client.rpc<Object?>('session_desk_customers_v1', params: {'p_workspace_id': workspaceId}),
    ),
  );

  /// Sorted here: the order of an embedded session's start is not one PostgREST orders the bookings by.
  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) async {
    final rows = await retryTransient(
      'session_desk_customer_bookings',
      () => _client
          .from('session_bookings')
          .select('id, state, cancelled_late, sessions(id, starts_at, services(name))')
          .eq('workspace_id', workspaceId)
          .eq('member_id', memberId)
          .order('created_datetime', ascending: false)
          .limit(_bookingCap),
    );
    return [for (final row in rows) DeskCustomerBooking.fromRow(row)]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
  }
}
