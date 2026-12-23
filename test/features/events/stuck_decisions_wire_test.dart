// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was never booked for a person without an account, as it crosses the
// wire: what is sent is what was seen, and what stays is read back.
import 'dart:convert';

import 'package:deskilo/core/data/sweep_throttle.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/data/supabase_event_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A repository whose server gives [answer] to every call and keeps what was
/// sent, by function.
({SupabaseEventRepository repository, Map<String, Object?> sent}) _wire(Object answer) {
  final sent = <String, Object?>{};
  final client = SupabaseClient(
    'https://canonical.example',
    'test-key',
    httpClient: MockClient((request) async {
      sent[request.url.pathSegments.last] = jsonDecode(request.body);
      return http.Response(
        jsonEncode(answer),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );
  addTearDown(client.dispose);
  return (repository: SupabaseEventRepository(
      client,
      sweeps: SweepThrottle(clock: FixedClock(DateTime.utc(2026, 10, 31)), interval: () => Duration.zero),
    ), sent: sent);
}

void main() {
  test('the list is read, and settling sends what was seen and reads what stays', () async {
    final read = _wire({
      'people': [
        {'member_id': 'm-1', 'charges': 2, 'charges_minor': 2450, 'payments': 0, 'payments_minor': 0, 'revision': 'r-7'},
      ],
    });
    final seen = (await read.repository.fetchStuckDecisions('ws-1')).single;
    expect(read.sent['stuck_decisions_v1'], {'p_workspace_id': 'ws-1'});
    expect((seen.memberId, seen.charges, seen.chargesMinor, seen.payments), ('m-1', 2, 2450, 0));

    final settle = _wire({
      'member_id': 'm-1', 'booked': true, 'charges': 2, 'charges_minor': 2450, 'payments': 0, 'payments_minor': 0,
      'stayed': 1, 'who': ['Marc'], 'replayed': false,
    });
    final done = await settle.repository.settleStuckDecision('ws-1', seen, book: true, requestId: 'q-1');
    expect((done.settled, done.stayed, done.waitsFor.single), (2, 1, 'Marc'));
    expect(settle.sent['stuck_decisions_settle_v1'], {
      'p_workspace_id': 'ws-1',
      'p_request_id': 'q-1',
      'p_member_id': 'm-1',
      'p_revision': 'r-7',
      'p_book': true,
    });
  });
}
