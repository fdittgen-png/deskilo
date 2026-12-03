// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the till's finalize of a German sale the TSE has not signed yet: the production adapter asks the
// counter-tse-de function once, with the sale's tenders as kind and amount (a card tender too), and finalizes once
// more; still unsigned, the second refusal is the answer -- one call, one retry, never a loop. Any other refusal is
// passed on as it came, and nothing is asked of the TSE.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/features/money/data/supabase_counter_till.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ws = '00000000-0000-4000-8000-000000000101';
const _receipt = '00000000-0000-4000-8000-000000000301';

/// An answer of the server: its body and status (the request is attached when it is answered).
typedef _Answer = ({Object body, int status});

_Answer _json(Object body, int status) => (body: body, status: status);

http.Response _respond(http.Request r, _Answer a) => http.Response(
  jsonEncode(a.body),
  a.status,
  headers: {'content-type': 'application/json'},
  request: r,
);

final _unsigned = {
  'code': DkCode.dkl01,
  'details':
      '{"reason": "tse_unsigned", "operation": "sign_fiscal", "country": "DE"}',
  'message': 'a German sale is final once the TSE signed it, or with its outage recorded',
  'hint': null,
};

final _sold = {
  'receipt_id': _receipt,
  'number': 'K-1',
  'totals': {
    'net_minor': '200',
    'tax_minor': '38',
    'gross_minor': '238',
    'currency': 'EUR',
  },
  'lines': <Object>[],
};

/// The server: finalize answers [finalizes] in turn; the function answers 200 and keeps what it was asked.
({SupabaseCounterTill till, List<String> calls, List<Object?> asked}) _server(
  List<_Answer> finalizes,
) {
  final calls = <String>[];
  final asked = <Object?>[];
  var next = 0;
  final client = SupabaseClient(
    'https://dev.invalid',
    'sb_publishable_test',
    httpClient: MockClient((r) async {
      calls.add(r.url.path);
      if (r.url.path.endsWith('/functions/v1/$tseFunction')) {
        asked.add(jsonDecode(r.body));
        return _respond(
          r,
          _json({
            'state': 'signed',
            'tse': {'state': 'signed', 'number': 42},
          }, 200),
        );
      }
      return _respond(r, finalizes[next++]);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (till: SupabaseCounterTill(client), calls: calls, asked: asked);
}

Future<TillSold> _finalize(SupabaseCounterTill till) => till.finalize(
  _ws,
  requestId: '00000000-0000-4000-8000-000000000901',
  receiptId: _receipt,
  expectedRevision: 1,
  tenders: const [
    TillTender(kind: 'cash', amountMinor: 138),
    TillTender(
      kind: 'card',
      amountMinor: 100,
      tenderId: '00000000-0000-4000-8000-000000000601',
    ),
  ],
);

void main() {
  test(
    'an unsigned German sale is signed once and finalized once more',
    () async {
      final s = _server([_json(_unsigned, 400), _json(_sold, 200)]);
      final sold = await _finalize(s.till);
      expect(sold.number, 'K-1');
      expect(s.calls, [
        '/rest/v1/rpc/counter_receipt_finalize_v1',
        '/functions/v1/$tseFunction',
        '/rest/v1/rpc/counter_receipt_finalize_v1',
      ]);
      expect(s.asked.single, {
        'workspace_id': _ws,
        'receipt_id': _receipt,
        'revision': 1,
        'tenders': [
          {'kind': 'cash', 'amount_minor': 138},
          {'kind': 'card', 'amount_minor': 100},
        ],
      });
    },
  );

  test('still unsigned after the TSE was asked: the refusal is the answer, after one call and one retry', () async {
    final s = _server([
      _json(_unsigned, 400),
      _json(_unsigned, 400),
      _json(_sold, 200),
    ]);
    Object? refused;
    try {
      await _finalize(s.till);
    } on Object catch (e) {
      refused = e;
    }
    expect(serverErrorCode(refused!), DkCode.dkl01);
    expect(s.calls.where((p) => p.endsWith(tseFunction)).length, 1);
    expect(
      s.calls.where((p) => p.endsWith('counter_receipt_finalize_v1')).length,
      2,
    );
  });

  test(
    'another refusal is passed on as it came, and nothing is asked of the TSE',
    () async {
      final s = _server([
        _json({
          'code': DkCode.dkl06,
          'details': '{"reason": "tender_sum"}',
          'message': 'm',
          'hint': null,
        }, 400),
      ]);
      Object? refused;
      try {
        await _finalize(s.till);
      } on Object catch (e) {
        refused = e;
      }
      expect(serverErrorCode(refused!), DkCode.dkl06);
      expect(s.asked, isEmpty);
    },
  );

  test('a sale outside the TSE rule is finalized at once', () async {
    final s = _server([_json(_sold, 200)]);
    expect((await _finalize(s.till)).receiptId, _receipt);
    expect(s.calls, ['/rest/v1/rpc/counter_receipt_finalize_v1']);
  });
}
