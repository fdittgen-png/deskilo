// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tax of an approved bill is stated and listed through the server: what is sent, what is read, and each refusal as
// its typed form.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_purchase_tax_repository.dart';
import 'package:deskilo/features/money/domain/purchase_tax_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late Map<String, Object?> sent;
  late String path;

  /// The repository against a server that answers [body] with [status].
  SupabasePurchaseTaxRepository answering(Object? body, {int status = 200}) {
    final client = SupabaseClient(
      'http://localhost:54321',
      'anon',
      httpClient: MockClient((request) async {
        path = request.url.pathSegments.last;
        sent = (jsonDecode(request.body) as Map).cast<String, Object?>();
        return http.Response(jsonEncode(body), status, request: request, headers: {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    return SupabasePurchaseTaxRepository(client);
  }

  const line = (lineNo: 1, ratePercent: 20.0, taxCents: 2000, deductibleCents: 1000, isService: null);

  test('states the lines and the date, and reads what was kept', () async {
    final repo = answering({
      'purchase_id': 'p',
      'event_id': 'e',
      'original_date': '2026-05-04',
      'lines': [
        {'line_no': 1, 'tax_rate_percent': 20, 'net_cents': 10000, 'tax_cents': 2000, 'recoverable_tax_cents': 1000, 'is_service': true},
      ],
    });
    final answer = await repo.stateTax('ws', 'p', lines: [line], requestId: 'r', originalDate: DateTime(2026, 5, 4));
    expect(path, 'qualify_purchase_tax_v1');
    expect(sent, {
      'p_workspace_id': 'ws',
      'p_request_id': 'r',
      'p_purchase_id': 'p',
      'p_lines': [
        {'line_no': 1, 'tax_rate_percent': 20, 'tax_cents': 2000, 'recoverable_tax_cents': 1000},
      ],
      'p_original_date': '2026-05-04',
    });
    expect((answer.purchaseId, answer.eventId, answer.originalDate), ('p', 'e', DateTime(2026, 5, 4)));
    expect(answer.lines.single, (lineNo: 1, ratePercent: 20.0, taxCents: 2000, deductibleCents: 1000, isService: true));
  });

  test('reads the bills left out with their reason', () async {
    final repo = answering([
      {
        'purchase_id': 'p',
        'reason': 'no_share',
        'kind': 'credit_note',
        'number': 'CN-1',
        'supplier': 'Printer',
        'day': '2026-05-04',
        'tax_cents': -2000,
        'currency': 'EUR',
      },
    ]);
    final left = (await repo.leftOut('ws', DateTime(2026, 4), DateTime(2026, 6, 30))).single;
    expect(path, 'vat_input_left_out_v1');
    expect(sent, {'p_workspace_id': 'ws', 'p_start': '2026-04-01', 'p_end': '2026-06-30'});
    expect((left.reason, left.creditNote, left.number, left.taxCents), (VatLeftOutReason.noShare, true, 'CN-1', -2000));
  });

  test('a refusal is thrown as its typed form, another error as it came', () async {
    Future<Object?> thrown(String code, [Object? details]) async {
      try {
        await answering({'code': code, 'message': 'no', 'details': details}, status: 400).stateTax(
          'ws', 'p', lines: [line], requestId: 'r');
      } on Object catch (e) {
        return e;
      }
      return null;
    }

    for (final why in PurchaseTaxRefusal.values) {
      expect(await thrown(why.code), isA<PurchaseTaxRefused>().having((e) => e.why, 'why', why));
    }
    expect(
      await thrown(DkCode.dkg11, '{"field": "lines[0].tax_cents", "line_no": 1, "reason": "not_the_rate"}'),
      isA<PurchaseTaxRefused>().having((e) => (e.field, e.reason), 'field', ('lines[0].tax_cents', 'not_the_rate')),
    );
    expect(
      await thrown(DkCode.dkx11, '{"problem": "self", "who": ["Ana"], "more": 2, "limit": 0}'),
      isA<PurchaseTaxRefused>().having((e) => (e.waits.who.single, e.waits.more), 'waits', ('Ana', 2)),
    );
    expect(await thrown(PgCode.insufficientPrivilege), isA<PostgrestException>());
  });
}
