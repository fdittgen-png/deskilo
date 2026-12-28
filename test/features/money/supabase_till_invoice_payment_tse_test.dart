// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5016 -- a till payment of an invoice in Germany that the TSE has not signed yet: the production adapter asks the
// counter-tse-de function once for the payment's transfer (kind invoice_payment: its request, session, invoice, amount
// and tenders) and sends the payment once more with the same request; still unsigned, the second refusal is the answer.
// Any other refusal is passed on as it came, and nothing is asked of the TSE. The reversal of a payment goes the same way
// (kind invoice_payment_reversal: its request, session, the receipt it takes back, and the second person's approval).
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/data/supabase_counter_till.dart';
import 'package:deskilo/features/money/data/supabase_till_invoice_payment.dart';
import 'package:deskilo/features/money/domain/till_invoice_payment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ws = '00000000-0000-4000-8000-000000000101';
const _session = '00000000-0000-4000-8000-000000000701';
const _invoice = '00000000-0000-4000-8000-000000000301';
const _request = '00000000-0000-4000-8000-000000000903';

typedef _Answer = ({Object body, int status});

Map<String, Object?> _refusal(String code, String reason) => {
  'code': code,
  'details': '{"reason": "$reason"}',
  'message': 'refused',
  'hint': null,
};

const _paid = {'receipt_id': '00000000-0000-4000-8000-000000000801', 'number': 'B-1', 'due_after_minor': '2000', 'replayed': false};

/// The server: the payment answers [payments] in turn; the function answers 200 and keeps what it was asked.
({SupabaseTillInvoicePayment port, List<Object?> asked, List<String> calls}) _server(List<_Answer> payments) {
  final asked = <Object?>[];
  final calls = <String>[];
  var next = 0;
  final client = SupabaseClient(
    'https://dev.invalid',
    'test-key',
    httpClient: MockClient((r) async {
      calls.add(r.url.path);
      final a = r.url.path.endsWith('/functions/v1/$tseFunction')
          ? (body: {'state': 'signed'}, status: 200)
          : payments[next++];
      if (r.url.path.endsWith('/functions/v1/$tseFunction')) asked.add(jsonDecode(r.body));
      return http.Response(jsonEncode(a.body), a.status, headers: {'content-type': 'application/json'}, request: r);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (port: SupabaseTillInvoicePayment(client), asked: asked, calls: calls);
}

Future<TillInvoicePaid> _pay(SupabaseTillInvoicePayment port) =>
    port.pay(_ws, requestId: _request, sessionId: _session, invoiceId: _invoice, amountMinor: 3000, tender: TillInvoiceTender.cash);

void main() {
  test('unsigned, the TSE is asked once for the payment\'s own transfer and the payment is sent once more', () async {
    final s = _server([(body: _refusal(DkCode.dkl01, 'tse_unsigned'), status: 400), (body: _paid, status: 200)]);
    final paid = await _pay(s.port);
    expect(paid.dueAfterMinor, 2000);
    expect(s.asked, [
      {
        'workspace_id': _ws,
        'transfer': {
          'request_id': _request,
          'call': {
            'kind': 'invoice_payment',
            'session_id': _session,
            'invoice_id': _invoice,
            'amount_minor': 3000,
            'tenders': [
              {'kind': 'cash', 'amount_minor': 3000},
            ],
          },
        },
      },
    ]);
  });

  test('an unsigned reversal asks once for its own transfer, with the receipt and the approval, and is sent once more', () async {
    const receipt = '00000000-0000-4000-8000-000000000801';
    const approval = '00000000-0000-4000-8000-000000000905';
    final s = _server([(body: _refusal(DkCode.dkl01, 'tse_unsigned'), status: 400), (body: _paid, status: 200)]);
    await s.port.reverse(_ws, requestId: _request, sessionId: _session, receiptId: receipt, approvalId: approval);
    expect(s.asked, [
      {
        'workspace_id': _ws,
        'transfer': {
          'request_id': _request,
          'call': {'kind': 'invoice_payment_reversal', 'session_id': _session, 'receipt_id': receipt, 'approval_id': approval},
        },
      },
    ]);
    expect(s.calls.where((c) => c.endsWith('counter_invoice_payment_reverse_v1')), hasLength(2));
  });

  test('still unsigned after the TSE was asked, the second refusal is the answer: never a loop', () async {
    final s = _server([
      (body: _refusal(DkCode.dkl01, 'tse_unsigned'), status: 400),
      (body: _refusal(DkCode.dkl01, 'tse_unsigned'), status: 400),
    ]);
    await expectLater(_pay(s.port), throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkl01)));
    expect(s.asked, hasLength(1));
  });

  test('any other refusal is passed on as it came, and the TSE is not asked', () async {
    final s = _server([(body: _refusal(DkCode.dkl19, 'due'), status: 400)]);
    await expectLater(_pay(s.port), throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkl19)));
    expect(s.asked, isEmpty);
  });
}
