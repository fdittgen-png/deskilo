// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/till_bill.dart';

/// The bills paid from the drawer, on the server.
class SupabaseTillBills implements TillBillsRepository {
  const SupabaseTillBills(this._client);

  final SupabaseClient _client;

  @override
  Future<List<TillBillWaiting>> waiting(String workspaceId) async {
    final rows = await _client.rpc<Object?>('till_bills_waiting_v1', params: {'p_workspace_id': workspaceId});
    return [for (final row in rows! as List) TillBillWaiting.fromJson(row)];
  }

  @override
  Future<TillBillAnswer> settle(String entryId, {required String requestId}) async => TillBillAnswer.fromJson(
    await _client.rpc<Object?>('till_bill_settle_v1', params: {'p_cash_entry_id': entryId, 'p_request_id': requestId}),
  );

  @override
  Future<TillBillAnswer> link(String entryId, {required String paymentId, required String requestId}) async =>
      TillBillAnswer.fromJson(
        await _client.rpc<Object?>(
          'till_bill_link_v1',
          params: {'p_cash_entry_id': entryId, 'p_payment_id': paymentId, 'p_request_id': requestId},
        ),
      );
}
