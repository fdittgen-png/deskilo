// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bills of a month as the server is asked for them: all people in one request; person by person on an installation
// that is not updated yet; and a refusal or a request that was stopped stays a failure, never a second round of requests.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_invoice_queries.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  /// The functions the server was asked for, in order.
  late List<String> asked;

  setUp(() => asked = []);

  http.Response json(http.Request request, int status, Object? body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request);

  Map<String, Object?> bill(int cents) => {
    'lines': [
      {'kind': 'subscription', 'label': 'Plan', 'quantity': 1, 'amount_cents': cents, 'vat_percent': 20},
    ],
    'total_cents': cents,
  };

  /// The reads on a server whose `preview_invoices_v1` answers with [month].
  SupabaseInvoiceQueries reads(http.Response Function(http.Request request) month) => SupabaseInvoiceQueries(
    SupabaseClient(
      'https://money.example',
      'sb_publishable_money',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final function = request.url.pathSegments.last;
        asked.add(function);
        if (function == 'preview_invoices_v1') return month(request);
        final member = (jsonDecode(request.body) as Map)['p_member_id'];
        return member == 'member-2'
            ? json(request, 500, {'code': PgCode.queryCanceled, 'message': 'canceling statement due to statement timeout'})
            : json(request, 200, bill(1200));
      }),
    ),
  );

  Future<({Set<String> billed, Set<String> failed})> month(SupabaseInvoiceQueries reads) async {
    final answer = await reads.previewMonth(
      workspaceId: 'ws-1',
      period: '2026-11',
      memberIds: ['member-1', 'member-2', 'member-3'],
    );
    return (billed: {...answer.bills.keys}, failed: answer.failed);
  }

  test('all people in one request', () async {
    final answer = await month(reads((request) => json(request, 200, {
      'members': [
        {'member_id': 'member-1', ...bill(1200)},
        {'member_id': 'member-2', 'failed': true},
      ],
    })));
    expect(answer.billed, {'member-1'});
    expect(answer.failed, {'member-2'});
    expect(asked, ['preview_invoices_v1']);
  });

  test('an installation that is not updated yet is asked person by person; a bill that fails names its person', () async {
    final answer = await month(reads((request) => json(request, 404, {
      'code': PgCode.pgrstFunctionNotFound,
      'message': 'Could not find the function public.preview_invoices_v1 in the schema cache',
    })));
    expect(answer.billed, {'member-1', 'member-3'});
    expect(answer.failed, {'member-2'});
    expect(asked, ['preview_invoices_v1', 'preview_invoice', 'preview_invoice', 'preview_invoice']);
  });

  test('a request that was refused or stopped is a failure and starts no other request', () async {
    for (final (status, code) in [(403, PgCode.insufficientPrivilege), (500, PgCode.queryCanceled)]) {
      asked = [];
      await expectLater(
        month(reads((request) => json(request, status, {'code': code, 'message': 'no'}))),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code)),
      );
      expect(asked, ['preview_invoices_v1']);
    }
  });
}
