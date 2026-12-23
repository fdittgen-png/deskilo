// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The credits that wait for an approval, as the server is asked for them: the
// credits of the match rows whose request is still pending, and no others.
import 'dart:convert';

import 'package:deskilo/features/money/data/supabase_invoice_queries.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/content_range.dart';

void main() {
  test('one read of the match rows with a credit and a pending request', () async {
    final seen = <Uri>[];
    final reads = SupabaseInvoiceQueries(
      SupabaseClient(
        'https://money.example',
        'sb_publishable_money',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          seen.add(request.url);
          return http.Response(
            jsonEncode([
              {
                'id': 'row-1',
                'credit_ledger_id': 'credit-1',
                'request': {'status': 'pending'},
              },
            ]),
            200,
            headers: {'content-type': 'application/json', ...contentRange(1)},
            request: request,
          );
        }),
      ),
    );
    expect(await reads.fetchWaitingCreditIds('ws-1'), {'credit-1'});
    final asked = seen.first.queryParameters;
    expect(seen.first.pathSegments.last, 'invoice_match_payments');
    // The table points at the requests by one named key; a row without a visible request is not answered.
    expect(asked['select'], 'id,credit_ledger_id,request:events!invoice_match_payments_event_id_fkey!inner(status)');
    expect(asked['workspace_id'], 'eq.ws-1');
    expect(asked['credit_ledger_id'], 'not.is.null');
    expect(asked['request.status'], 'eq.pending');
  });
}
