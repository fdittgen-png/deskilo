// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The paid sales without a receipt on the server (`counter_hanging_receipts_v1`, `counter_receipt_end_v1`). A German sale
// that ends has its TSE transaction cancelled, as a basket that is let go.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/counter_hanging.dart';
import 'tse_lifecycle.dart';

/// Reads the paid sales without a receipt and records what was given back.
class SupabaseCounterHanging implements CounterHangingPort {
  const SupabaseCounterHanging(this._client);

  final SupabaseClient _client;

  @override
  Future<List<HangingSale>> hanging(String workspaceId) async {
    final out = JsonReader.of(
      await _client.rpc<Object?>('counter_hanging_receipts_v1', params: {'p_workspace_id': workspaceId}),
      context: 'counter_hanging_receipts',
    );
    return [for (final row in out.requiredList('receipts')) HangingSale.fromJson(row)];
  }

  @override
  Future<int> giveBack(String workspaceId, {required String requestId, required String receiptId, required String reference, String? approvalId}) async {
    final out = JsonReader.of(
      await _client.rpc<Object?>('counter_receipt_end_v1', params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_receipt_id': receiptId,
        'p_reference': reference,
        'p_approval_id': approvalId,
      }),
      context: 'counter_receipt_end',
    );
    if (out.objectOrAbsent('tse').stringOrNull('receipt_id') case final signed?) {
      await askTseLifecycle(_client, workspaceId, signed, TseLifecycleAction.cancel);
    }
    return out.integer('given_back_minor');
  }
}
