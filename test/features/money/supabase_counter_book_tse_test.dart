// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4611 -- a correction of a German sale the TSE has not signed yet: the production adapter asks the counter-tse-de
// function once, with the correction itself (its request, the original and its lines), and corrects once more with the
// same request; still unsigned, the second refusal is the answer -- one call, one retry, never a loop. Any other refusal
// is passed on as it came, and nothing is asked of the TSE.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/features/money/data/supabase_counter_book.dart';
import 'package:deskilo/features/money/data/supabase_counter_till.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ws = '00000000-0000-4000-8000-000000000101';
const _original = '00000000-0000-4000-8000-000000000301';
const _line = '00000000-0000-4000-8000-000000000401';
const _request = '00000000-0000-4000-8000-000000000901';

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
  'message': 'a German correction is final once the TSE signed it, or with its outage recorded',
  'hint': null,
};

final _corrected = {
  'receipt_id': '00000000-0000-4000-8000-000000000302',
  'number': 'K-2',
};

/// The server: the correction answers [corrections] in turn; the function answers 200 and keeps what it was asked.
({SupabaseCounterBook book, List<String> calls, List<Object?> asked}) _server(
  List<_Answer> corrections,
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
            'tse': {'state': 'signed', 'number': 43},
          }, 200),
        );
      }
      return _respond(r, corrections[next++]);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (book: SupabaseCounterBook(client), calls: calls, asked: asked);
}

Future<String> _correct(SupabaseCounterBook book) => book.correct(
  _ws,
  requestId: _request,
  originalId: _original,
  lines: const [CounterBookQuantity(lineId: _line, quantity: '1')],
  reason: 'returned',
);

void main() {
  test('an unsigned German correction is signed once and made once more with the same request', () async {
    final s = _server([_json(_unsigned, 400), _json(_corrected, 200)]);
    expect(await _correct(s.book), 'K-2');
    expect(s.calls, [
      '/rest/v1/rpc/counter_receipt_correct_v1',
      '/functions/v1/$tseFunction',
      '/rest/v1/rpc/counter_receipt_correct_v1',
    ]);
    expect(s.asked.single, {
      'workspace_id': _ws,
      'correction': {
        'request_id': _request,
        'original_id': _original,
        'body': {
          'lines': [
            {'corrects_line_id': _line, 'quantity': '1'},
          ],
          'reason': 'returned',
        },
      },
    });
  });

  test('still unsigned after the TSE was asked: the refusal is the answer, after one call and one retry', () async {
    final s = _server([
      _json(_unsigned, 400),
      _json(_unsigned, 400),
      _json(_corrected, 200),
    ]);
    Object? refused;
    try {
      await _correct(s.book);
    } on Object catch (e) {
      refused = e;
    }
    expect(serverErrorCode(refused!), DkCode.dkl01);
    expect(s.calls.where((p) => p.endsWith(tseFunction)).length, 1);
    expect(
      s.calls.where((p) => p.endsWith('counter_receipt_correct_v1')).length,
      2,
    );
  });

  test(
    'another refusal is passed on as it came, and nothing is asked of the TSE',
    () async {
      final s = _server([
        _json({
          'code': DkCode.dkl08,
          'details': '{"reason": "beyond_original"}',
          'message': 'm',
          'hint': null,
        }, 400),
      ]);
      Object? refused;
      try {
        await _correct(s.book);
      } on Object catch (e) {
        refused = e;
      }
      expect(serverErrorCode(refused!), DkCode.dkl08);
      expect(s.asked, isEmpty);
    },
  );

  test('a correction outside the TSE rule is made at once', () async {
    final s = _server([_json(_corrected, 200)]);
    expect(await _correct(s.book), 'K-2');
    expect(s.calls, ['/rest/v1/rpc/counter_receipt_correct_v1']);
  });

  test('#4614 an unsigned German refund asks the TSE once for its transfer and is recorded once more', () async {
    final s = _server([
      _json(_unsigned, 400),
      _json({
        'correction_id': _original,
        'refunded_minor': '238',
        'left_minor': '0',
        'replayed': false,
      }, 200),
    ]);
    await s.book.refund(
      _ws,
      requestId: _request,
      correctionId: _original,
      parts: const [
        CounterRefundPart(kind: 'cash', amountMinor: 238, tillId: _line),
      ],
    );
    expect(s.calls, [
      '/rest/v1/rpc/counter_refund_v1',
      '/functions/v1/$tseFunction',
      '/rest/v1/rpc/counter_refund_v1',
    ]);
    expect(s.asked.single, {
      'workspace_id': _ws,
      'transfer': {
        'request_id': _request,
        'call': {
          'kind': 'refund',
          'correction_id': _original,
          'refunds': [
            {'kind': 'cash', 'amount_minor': 238, 'till_id': _line},
          ],
        },
      },
    });
  });
}
