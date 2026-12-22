// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day behind an account credit, as the server is asked for it: one read
// per step back, the payment's days beside the match row, until the payment
// no match made.
import 'dart:convert';

import 'package:deskilo/features/money/data/supabase_invoice_queries.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The reads over [made]: credit id → the match row that made it; each request is kept in [seen].
SupabaseInvoiceQueries _reads(Map<String, Map<String, Object?>> made, List<Uri> seen) => SupabaseInvoiceQueries(
  SupabaseClient(
    'https://money.example',
    'sb_publishable_money',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      seen.add(request.url);
      final credit = request.url.queryParameters['credit_ledger_id']!.substring('eq.'.length);
      return http.Response(
        jsonEncode([?made[credit]]),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  ),
);

/// A match row paid by [payment], received on [day] or, without one, booked on 11 December.
Map<String, Object?> _paidBy(String payment, {String? day}) => {
  'payment_ledger_id': payment,
  'payment': {'occurred_on': day, 'created_at': '2026-12-11T09:00:00Z'},
};

void main() {
  test('a credit made from a credit answers the day of the payment received first', () async {
    final seen = <Uri>[];
    final reads = _reads({
      'credit-2': _paidBy('credit-1'),
      'credit-1': _paidBy('payment', day: '2026-12-10'),
    }, seen);
    final day = await reads.creditReceiptDay(workspaceId: 'ws-1', creditLedgerId: 'credit-2');
    expect((day!.occurredOn!.month, day.occurredOn!.day), (12, 10));
    expect(seen.map((u) => u.pathSegments.last).toSet(), {'invoice_match_payments'});
    expect(seen, hasLength(3), reason: 'two steps back and the one that finds no match');
    expect(
      seen.first.queryParameters['select'],
      'payment_ledger_id,payment:ledger_entries!invoice_match_payments_payment_ledger_id_fkey(occurred_on,created_at)',
    );
  });

  test('a payment with no day of its own answers when it was booked', () async {
    final day = await _reads({'credit': _paidBy('payment')}, []).creditReceiptDay(
      workspaceId: 'ws-1',
      creditLedgerId: 'credit',
    );
    expect(day!.occurredOn, isNull);
    expect(day.createdAt.toUtc(), DateTime.utc(2026, 12, 11, 9));
  });

  test('no match made it, or its payment may not be read: no day', () async {
    expect(await _reads({}, []).creditReceiptDay(workspaceId: 'ws-1', creditLedgerId: 'credit'), isNull);
    final hidden = _reads({
      'credit': {'payment_ledger_id': 'payment', 'payment': null},
    }, []);
    expect(await hidden.creditReceiptDay(workspaceId: 'ws-1', creditLedgerId: 'credit'), isNull);
  });
}
