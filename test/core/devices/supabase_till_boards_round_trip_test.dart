// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4455 terminal_real_adapter -- the production adapter, not the Demo fake, through the owner's whole round trip:
// a code for a scanned board, the board waiting for approval, a wrong fingerprint refused, the approval, another
// business's owner refused, the removal, and a removal of a board already removed. A real SupabaseClient speaks HTTP to
// a server that answers, call by call, what the dev database answered in one rolled-back run
// (test/fixtures/till_boards/round_trip.json); every call must ask exactly what was asked there.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/devices/data/supabase_device_boards.dart';
import 'package:deskilo/core/devices/device_board.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The recorded server: answers the owner's calls in their recorded order, and refuses any other call.
class _Recorded {
  _Recorded(this.steps);

  final List<Map<String, Object?>> steps;
  int next = 0;

  late final SupabaseClient client = SupabaseClient(
    'https://dev.invalid',
    'sb_publishable_test',
    httpClient: MockClient(_answer),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  Future<http.Response> _answer(http.Request r) async {
    final step = steps[next++];
    expect(
      r.url.path,
      '/rest/v1/rpc/${step['fn']}',
      reason: 'call ${next - 1}',
    );
    expect(
      jsonDecode(r.body),
      step['params'],
      reason: 'call ${next - 1} asks what the recorded run asked',
    );
    final refusal = step['refusal'] as Map<String, Object?>?;
    return http.Response(
      jsonEncode(refusal == null ? step['answer'] : {...refusal, 'hint': null}),
      refusal == null ? 200 : 400,
      headers: {'content-type': 'application/json'},
      request: r,
    );
  }
}

void main() {
  final doc = jsonDecode(
    File('test/fixtures/till_boards/round_trip.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final all = [
    for (final s in doc['steps']! as List<Object?>) s! as Map<String, Object?>,
  ];
  final owners = [
    for (final s in all)
      if (s['by'] != 'board') s,
  ];
  final code0 = owners.first['params']! as Map<String, Object?>;

  test('the recorded run is the round trip: the board claims the code once, its second claim is refused, it reports a payment', () {
    final board = [
      for (final s in all)
        if (s['by'] == 'board')
          (fn: s['fn'], answer: s['answer']! as Map<String, Object?>),
    ];
    expect(
      board.map(
        (b) => b.answer['ok'] == true
            ? b.answer['status'] ?? b.fn
            : b.answer['reason'],
      ),
      ['pending_approval', 'pair_used', 'till_terminal_pending_report_v1'],
    );
  });

  test('the owner connects, approves and removes a board through the production adapter', () async {
    final server = _Recorded(owners);
    final boards = SupabaseTillBoards(server.client);
    final ws = code0['p_workspace_id']! as String;

    final code = await boards.code(
      ws,
      code0['p_till_id']! as String,
      DeviceCode(
        shortId: (code0['p_device_id']! as String)
            .substring(0, 8)
            .toUpperCase(),
        profile: BoardProfile.e32r40t,
        proof: 0,
        id: code0['p_device_id']! as String,
        secretHash: code0['p_secret_hash']! as String,
      ),
    );
    expect(
      [code.code, code.expiresAt],
      ['MNF8-PD0N-DEVH', DateTime.utc(2026, 12, 3, 8, 7, 50, 504, 315)],
    );

    final waiting = (await boards.boards(ws)).single;
    expect(
      [
        waiting.status,
        waiting.tillName,
        waiting.fingerprint,
        waiting.profile,
        waiting.firmware,
      ],
      [
        TillBoardStatus.pendingApproval,
        'Front counter',
        '4CA1-4526',
        BoardProfile.e32r40t,
        '1.0.4',
      ],
    );

    await expectLater(
      boards.approve(waiting.id, 'ZZZZ-ZZZZ'),
      throwsA(
        isA<TillBoardRefused>().having(
          (e) => e.reason,
          'reason',
          TillBoardRefusal.proof,
        ),
      ),
    );
    await boards.approve(waiting.id, waiting.fingerprint);
    // the board then reports the payment it keeps: the owner's list names it, and when the board was last heard
    final paired = (await boards.boards(ws)).single;
    expect(paired.status, TillBoardStatus.paired);
    final p = paired.pending!;
    expect(
      [p.amountMinor, p.currency, p.requestId],
      ['1250', 'EUR', '00000000-0000-4000-8000-445500000701'],
    );
    expect(paired.lastSeen, DateTime.utc(2026, 12, 3, 8, 2, 50, 504, 315));
    expect(waiting.pending, isNull, reason: 'before the report it kept none');

    await expectLater(
      boards.revoke(waiting.id),
      throwsA(
        isA<TillBoardRefused>().having(
          (e) => e.reason,
          'reason',
          TillBoardRefusal.notAllowed,
        ),
      ),
      reason: 'another business\'s owner',
    );
    expect(
      await boards.revoke(waiting.id),
      isTrue,
      reason: 'a board that keeps a payment stays removable',
    );
    expect(await boards.boards(ws), isEmpty);
    expect(
      await boards.revoke(waiting.id),
      isFalse,
      reason: 'a board already removed',
    );
    expect(server.next, owners.length, reason: 'every recorded call was made');
  });
}
