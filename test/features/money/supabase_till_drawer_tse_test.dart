// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4614 -- cash paid in or out of a German till the TSE has not signed yet: the production adapter asks the
// counter-tse-de function once for the entry's transfer (its request and the entry itself) and records once more with
// the same request; still unsigned, the second refusal is the answer. Any other refusal is passed on as it came.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/features/money/data/supabase_counter_till.dart';
import 'package:deskilo/features/money/data/supabase_till_drawer.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ws = '00000000-0000-4000-8000-000000000101';
const _session = '00000000-0000-4000-8000-000000000701';
const _request = '00000000-0000-4000-8000-000000000902';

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
  'message': 'money moved at a German till is recorded once the TSE signed it, or with its outage recorded',
  'hint': null,
};

final _made = {
  'entry_id': '00000000-0000-4000-8000-000000000801',
  'session_id': _session,
  'kind': 'paid_out',
  'amount_minor': '2000',
  'replayed': false,
};

/// The server: the entry answers [entries] in turn; the function answers 200 and keeps what it was asked.
({SupabaseTillDrawer drawer, List<String> calls, List<Object?> asked}) _server(
  List<_Answer> entries,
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
            'tse': {'state': 'signed', 'number': 44},
          }, 200),
        );
      }
      return _respond(r, entries[next++]);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (drawer: SupabaseTillDrawer(client), calls: calls, asked: asked);
}

Future<DrawerEntryMade> _paidOut(SupabaseTillDrawer drawer) => drawer.cashEntry(
  _ws,
  requestId: _request,
  sessionId: _session,
  entry: const DrawerEntry(
    kind: 'paid_out',
    amountMinor: 2000,
    reason: 'expense',
  ),
);

void main() {
  test(
    'an unsigned German paid-out asks the TSE once and is recorded once more',
    () async {
      final s = _server([_json(_unsigned, 400), _json(_made, 200)]);
      expect((await _paidOut(s.drawer)).amountMinor, 2000);
      expect(s.calls, [
        '/rest/v1/rpc/counter_cash_entry_v1',
        '/functions/v1/$tseFunction',
        '/rest/v1/rpc/counter_cash_entry_v1',
      ]);
      expect(s.asked.single, {
        'workspace_id': _ws,
        'transfer': {
          'request_id': _request,
          'call': {
            'kind': 'paid_out',
            'session_id': _session,
            'amount_minor': 2000,
            'reason': 'expense',
            'purchase_document_id': null,
          },
        },
      });
    },
  );

  test('still unsigned after the TSE was asked: the refusal is the answer, never a loop', () async {
    final s = _server([
      _json(_unsigned, 400),
      _json(_unsigned, 400),
      _json(_made, 200),
    ]);
    Object? refused;
    try {
      await _paidOut(s.drawer);
    } on Object catch (e) {
      refused = e;
    }
    expect(serverErrorCode(refused!), DkCode.dkl01);
    expect(s.calls.where((p) => p.endsWith(tseFunction)).length, 1);
  });

  test(
    'another refusal is passed on, and nothing is asked of the TSE',
    () async {
      final s = _server([
        _json({
          'code': DkCode.dkl13,
          'details': '{"reason": "reason_unknown"}',
          'message': 'm',
          'hint': null,
        }, 400),
      ]);
      Object? refused;
      try {
        await _paidOut(s.drawer);
      } on Object catch (e) {
        refused = e;
      }
      expect(serverErrorCode(refused!), DkCode.dkl13);
      expect(s.asked, isEmpty);
    },
  );
}
