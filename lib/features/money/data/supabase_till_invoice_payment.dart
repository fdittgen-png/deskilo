// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4970 -- the server's payment of an invoice at the till (counter_invoice_payment_v1, 1171), and #5031 its reversal
// (counter_invoice_payment_reverse_v1, 1174). #5016 -- a German till's payment is signed by its TSE first (1188), and so is
// its reversal.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/till_invoice_payment.dart';
import 'tse_signed_command.dart';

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
  }) async {
    final tenders = [
      {'kind': tender.name, 'amount_minor': amountMinor},
    ];
    // #5016 -- in Germany, under the register obligation, the TSE signs the payment first: asked once, sent once more
    return TillInvoicePaid.fromJson(await tseSignedCommand(_client, workspaceId,
        command: () => _client.rpc<Object?>('counter_invoice_payment_v1', params: {
              'p_workspace_id': workspaceId,
              'p_request_id': requestId,
              'p_till_session_id': sessionId,
              'p_invoice_id': invoiceId,
              'p_amount_minor': amountMinor,
              'p_tenders': tenders,
            }),
        ask: {
          'transfer': {
            'request_id': requestId,
            'call': {'kind': 'invoice_payment', 'session_id': sessionId, 'invoice_id': invoiceId, 'amount_minor': amountMinor, 'tenders': tenders},
          },
        },
        what: 'the payment of an invoice'));
  }

  @override
  Future<TillInvoicePaid> reverse(
    String workspaceId, {
    required String requestId,
    required String? sessionId,
    required String receiptId,
    String? approvalId,
  }) async =>
      // in Germany the TSE signs the money given back as it signed the payment: asked once, sent once more
      TillInvoicePaid.fromJson(await tseSignedCommand(_client, workspaceId,
          command: () => _client.rpc<Object?>('counter_invoice_payment_reverse_v1', params: {
                'p_workspace_id': workspaceId,
                'p_request_id': requestId,
                'p_till_session_id': sessionId,
                'p_receipt_id': receiptId,
                'p_approval_id': ?approvalId,
              }),
          ask: {
            'transfer': {
              'request_id': requestId,
              'call': {
                'kind': 'invoice_payment_reversal',
                'session_id': sessionId,
                'receipt_id': receiptId,
                'approval_id': ?approvalId,
              },
            },
          },
          what: 'the reversal of a payment of an invoice'));
}
