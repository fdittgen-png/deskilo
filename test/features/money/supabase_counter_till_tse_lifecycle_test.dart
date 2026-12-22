// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4931 -- the production till adapter follows a German sale's TSE transaction from its first line: a draft that names
// its transaction has it synced at the TSE (`counter-tse-de`, `lifecycle`), a draft refused while the TSE finishes the
// sale (`tse_paying`) has the payment cancelled once and is sent once more, an emptied basket cancels the sale with its
// reason, and a closed session is followed by the sweep. A draft that names none asks nothing of the TSE.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/features/money/data/supabase_counter_till.dart';
import 'package:deskilo/features/money/data/supabase_till_drawer.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/until_true.dart';

const _ws = '00000000-0000-4000-8000-000000000101';
const _receipt = '00000000-0000-4000-8000-000000000301';

final _paying = {
  'code': DkCode.dkl03,
  'details': '{"reason": "tse_paying"}',
  'message': 'the TSE is finishing this sale: it is paid or cancelled first',
  'hint': null,
};

Map<String, Object?> _draft({bool sync = true}) => {
  'receipt_id': _receipt,
  'revision': 2,
  'state': 'draft',
  'currency': 'EUR',
  'totals': {'net_minor': '200', 'tax_minor': '38', 'gross_minor': '238', 'currency': 'EUR'},
  'lines': <Object>[],
  'issue_receipt': 'supported',
  if (sync) 'tse': {'receipt_id': _receipt, 'tx_id': '00000000-0000-4000-8000-000000000501', 'action': 'sync'},
};

/// The server: each database call answers [answers] in turn, the function 200; what the function was asked is kept.
({SupabaseClient client, List<String> calls, List<Object?> asked}) _server(List<({Object body, int status})> answers) {
  final calls = <String>[];
  final asked = <Object?>[];
  var next = 0;
  final client = SupabaseClient(
    'https://dev.invalid',
    'test-public-key',
    httpClient: MockClient((r) async {
      calls.add(r.url.path);
      final fn = r.url.path.endsWith('/functions/v1/$tseFunction');
      if (fn) asked.add(jsonDecode(r.body));
      final a = fn ? (body: <String, Object?>{'state': 'requested'}, status: 200) : answers[next++];
      return http.Response(jsonEncode(a.body), a.status, headers: {'content-type': 'application/json'}, request: r);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (client: client, calls: calls, asked: asked);
}

Future<TillDraft> _change(SupabaseCounterTill till) => till.draft(
  _ws,
  requestId: '00000000-0000-4000-8000-000000000901',
  lines: const [TillLine(itemId: '00000000-0000-4000-8000-000000000401', name: 'Brot', unit: 'piece', quantity: '1')],
  receiptId: _receipt,
  expectedRevision: 1,
);

void main() {
  test('a draft that names its transaction has it synced at the TSE, the draft answered as it came', () async {
    final s = _server([(body: _draft(), status: 200)]);
    final draft = await _change(SupabaseCounterTill(s.client));
    await untilTrue(() => s.asked.isNotEmpty, reason: 'the TSE was never asked');
    expect(draft.revision, 2);
    expect(s.asked, [
      {'workspace_id': _ws, 'lifecycle': {'receipt_id': _receipt, 'action': 'sync'}},
    ]);
  });

  test('a draft that names none asks nothing of the TSE', () async {
    final s = _server([(body: _draft(sync: false), status: 200)]);
    await _change(SupabaseCounterTill(s.client));
    await pumpEventQueue();
    expect(s.asked, isEmpty);
  });

  test('a basket waiting for its payment\'s outcome: the payment is cancelled once, the draft sent once more', () async {
    final s = _server([(body: _paying, status: 400), (body: _draft(sync: false), status: 200)]);
    expect((await _change(SupabaseCounterTill(s.client))).revision, 2);
    expect(s.asked, [
      {'workspace_id': _ws, 'lifecycle': {'receipt_id': _receipt, 'action': 'cancel'}},
    ]);
    expect(s.calls.where((p) => p.endsWith('counter_receipt_draft_v1')).length, 2);
  });

  test('still refused after the cancellation: the refusal is the answer, never a loop', () async {
    final s = _server([(body: _paying, status: 400), (body: _paying, status: 400)]);
    Object? refused;
    try {
      await _change(SupabaseCounterTill(s.client));
    } on Object catch (e) {
      refused = e;
    }
    expect(serverErrorCode(refused!), DkCode.dkl03);
    expect(s.asked, hasLength(1));
  });

  test('an emptied basket cancels the sale at the TSE with its reason', () async {
    final s = _server(const []);
    await SupabaseCounterTill(s.client).emptied(_ws, _receipt);
    expect(s.asked, [
      {'workspace_id': _ws, 'lifecycle': {'receipt_id': _receipt, 'action': 'emptied'}},
    ]);
  });

  test('a closed session is followed by the sweep of the sales left open', () async {
    final s = _server([
      (
        body: {
          'session_id': '00000000-0000-4000-8000-000000000701',
          'expected_minor': '0',
          'counted_minor': '0',
          'difference_minor': '0',
          'banked_minor': '0',
          'unresolved_card_minor': '0',
        },
        status: 200,
      ),
    ]);
    await SupabaseTillDrawer(s.client).closeSession(
      _ws,
      requestId: '00000000-0000-4000-8000-000000000902',
      sessionId: '00000000-0000-4000-8000-000000000701',
      count: const DrawerCount(countedMinor: 0, bankedMinor: 0),
    );
    await untilTrue(() => s.asked.isNotEmpty, reason: 'the sweep was never sent');
    expect(s.asked, [
      {'workspace_id': _ws, 'sweep': <String, Object?>{}},
    ]);
  });
}
