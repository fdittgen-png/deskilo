// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4970 -- the server's payment of an invoice at the till (counter_invoice_payment_v1, 1167).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/till_invoice_payment.dart';

class SupabaseTillInvoicePayment implements TillInvoicePaymentPort {
  SupabaseTillInvoicePayment(this._client);

  final SupabaseClient _client;

  @override
  Future<TillInvoicePaid> pay(
    String workspaceId, {
    required String requestId,
    required String? sessionId,
    required String invoiceId,
    required int amountMinor,
    required TillInvoiceTender tender,
  }) async =>
      TillInvoicePaid.fromJson(await _client.rpc<Object?>('counter_invoice_payment_v1', params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_till_session_id': sessionId,
        'p_invoice_id': invoiceId,
        'p_amount_minor': amountMinor,
        'p_tenders': [
          {'kind': tender.name, 'amount_minor': amountMinor},
        ],
      }));
}
